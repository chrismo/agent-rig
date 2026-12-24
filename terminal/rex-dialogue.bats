#!/usr/bin/env bats

# Loads dialogue.lua against a stub rex, then runs the Lua assertions in $1.
# `open(md)` gives a block showing md; `screen(b, w, h)` draws it to text rows.
check() {
  run lua - "$BATS_TEST_DIRNAME/rex/dialogue.lua" "$1" <<'LUA'
local file, assertions = arg[1], arg[2]
local len = utf8.len
files = {}
rex = {
  block_type = function(d) def = d end,
  exec = function(argv)
    local body = files[argv[#argv]]
    return { ok = body ~= nil, stdout = body or "", stderr = body and "" or "No such file" }
  end,
  session = {
    focus_block = function(args)
      if gone then return nil, "not found" end
      focused = args.block_id
      return {}
    end,
  },
  text = {
    width = function(s) return len(s) end,
    pad = function(s, w) return s .. (" "):rep(w - len(s)) end,
    truncate = function(s, w) return s:sub(1, (utf8.offset(s, w + 1) or #s + 1) - 1) end,
    wrap = function(s, w)
      local rows, row = {}, ""
      for word in s:gmatch("%S+") do
        if row ~= "" and len(row) + 1 + len(word) > w then rows[#rows + 1] = row row = word
        else row = row == "" and word or row .. " " .. word end
      end
      rows[#rows + 1] = row
      return rows
    end,
  },
  tui = { style = function(s) return function(text) return { text = text, style = s } end end },
}
table.move = nil -- Rex's Lua doesn't have it.
dofile(file)

function open(md)
  files["/d.md"] = md
  local b = { options = { path = "/d.md" }, state = {}, ticks = {}, timers = {} }
  function b:every(_, fn) self.ticks[#self.ticks + 1] = fn end
  function b:after(_, fn) self.timers[#self.timers + 1] = fn end
  function b:set_title(t) self.title = t end
  function b:copy(text) self.copied = text end
  def.create(b)
  return b
end
function edit(b, md) files["/d.md"] = md for _, fn in ipairs(b.ticks) do fn(b) end end
function press(b, ...) for _, k in ipairs({ ... }) do def.keys[k](b) end end
function wait(b) local due = b.timers b.timers = {} for _, fn in ipairs(due) do fn(b) end end
function selected(b) return def.methods.selected.run(b) end
function screen(b, w, h)
  local rows, styles = {}, {}
  for y = 1, h do rows[y] = "" end
  local frame = { width = w, height = h }
  -- Rex counts cells from 1, and clips row or column 0 without an error.
  function frame:print(x, y, s)
    assert(x >= 1 and y >= 1 and y <= h, "drew outside the pane at " .. x .. "," .. y)
    local text = type(s) == "table" and s.text or s
    assert(x - 1 + len(text) <= w, "drew past the right edge: " .. text)
    rows[y] = rows[y] .. (" "):rep(x - 1 - len(rows[y])) .. text
    if type(s) == "table" then styles[y] = s.style end
  end
  def.draw(b, frame)
  local out = {}
  for y = 1, h do out[#out + 1] = (rows[y]:gsub("%s+$", "")) end
  return table.concat(out, "\n"), styles, rows
end
function eq(got, want) assert(got == want, "got " .. tostring(got) .. ", want " .. tostring(want)) end
function has(s, sub) assert(s:find(sub, 1, true), "missing '" .. sub .. "' in:\n" .. s) end
function lacks(s, sub) assert(not s:find(sub, 1, true), "unexpected '" .. sub .. "' in:\n" .. s) end

DOC = [[
# Outline
- parser
  - tokens (open)
  - errors
- cache

# Decisions
- keep it stateless

# Todos
- [ ] write docs
- [x] fix build
]]
assert(load(assertions))()
LUA
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "sections can be selected, starting with the first" {
  check '
    local b = open(DOC) local s = selected(b)
    eq(s.text, "Outline") eq(s.section, "Outline") eq(s.line, 1)
    press(b, "down") s = selected(b) eq(s.text, "parser") eq(s.section, "Outline") eq(s.line, 2)'
}

@test "down goes through every line and stops at the end, up at the start" {
  check '
    local b, seen = open(DOC), {}
    for _ = 1, 20 do seen[#seen + 1] = selected(b).text press(b, "down") end
    eq(table.concat(seen, "|", 1, 10), "Outline|parser|tokens (open)|errors|cache|Decisions|keep it stateless|Todos|write docs|1 done")
    eq(seen[20], "1 done")
    for _ = 1, 20 do press(b, "up") end eq(selected(b).text, "Outline")'
}

@test "home and end jump to the ends" {
  check 'local b = open(DOC) press(b, "end") eq(selected(b).text, "1 done") press(b, "home") eq(selected(b).text, "Outline")'
}

@test "left folds a section, right unfolds it" {
  check '
    local b = open(DOC) press(b, "left")
    local s = screen(b, 40, 20) has(s, "▸ Outline (4)") lacks(s, "parser") has(s, "keep it stateless")
    press(b, "down") eq(selected(b).text, "Decisions")
    press(b, "up", "right") s = screen(b, 40, 20) has(s, "parser") lacks(s, "▸ Outline")'
}

@test "left folds an item with items under it" {
  check '
    local b = open(DOC) press(b, "down", "left")
    local s = screen(b, 40, 20) has(s, "▸ parser (2)") lacks(s, "tokens") has(s, "• cache")'
}

@test "left with nothing to fold goes to what it is under" {
  check '
    local b = open(DOC) press(b, "down", "down", "down") eq(selected(b).text, "errors")
    press(b, "left") eq(selected(b).text, "parser") press(b, "left", "left") eq(selected(b).text, "Outline")
    has((screen(b, 40, 20)), "▸ parser") lacks((screen(b, 40, 20)), "▸ Outline")'
}

@test "enter copies the line and goes to the agent that opened the pane" {
  check '
    local b = open(DOC) b.options.agent = "block:agent" press(b, "down", "down", "enter")
    eq(b.copied, "tokens (open)") wait(b) eq(focused, "block:agent")
    lacks((screen(b, 40, 20)), "copied")'
}

@test "enter leaves the pane only after the copy, which the app ignores from an unfocused pane" {
  check '
    local b = open(DOC) b.options.agent = "block:agent" press(b, "enter")
    eq(b.copied, "Outline") eq(focused, nil) wait(b) eq(focused, "block:agent")'
}

@test "the copied line has no (now) in it" {
  check 'local b = open("- here (now)\n") press(b, "enter") eq(b.copied, "here")'
}

@test "without an agent, or when its pane is gone, enter copies and says so until the next key" {
  check '
    local b = open(DOC) press(b, "enter") wait(b) eq(b.copied, "Outline") eq(focused, nil)
    has((screen(b, 40, 6)), "copied") press(b, "down") lacks((screen(b, 40, 6)), "copied")
    gone = true b.options.agent = "block:agent" press(b, "enter") wait(b)
    eq(b.copied, "parser") has((screen(b, 40, 6)), "copied")'
}

@test "enter opens and closes the finished todos instead" {
  check '
    local b = open(DOC) press(b, "end", "enter") has((screen(b, 40, 20)), "fix build") eq(b.copied, nil)
    press(b, "enter") lacks((screen(b, 40, 20)), "fix build")'
}

@test "what is folded stays folded through an edit" {
  check '
    local b = open(DOC) press(b, "left")
    edit(b, (DOC:gsub("%- cache", "- cache\n- parrots")))
    local s = screen(b, 40, 20) has(s, "▸ Outline (5)") lacks(s, "parrots")'
}

@test "two items with the same text fold separately" {
  check '
    local b = open("# A\n- x\n  - one\n# B\n- x\n  - two\n") press(b, "down", "left")
    local s = screen(b, 40, 20) lacks(s, "one") has(s, "two")'
}

@test "finished todos start folded into one line, below the unfinished" {
  check '
    local b = open("# Todos\n- [x] first\n  - detail\n- [ ] second\n- [x] third\n")
    local s = screen(b, 40, 20) has(s, "☐ second\n▸ 2 done") lacks(s, "first") lacks(s, "detail") lacks(s, "third")
    press(b, "end", "right") s = screen(b, 40, 20)
    has(s, "▾ 2 done\n  ☑ first\n    • detail\n  ☑ third")
    press(b, "down") eq(selected(b).text, "first") eq(selected(b).line, 2) eq(#selected(b).under, 0)'
}

@test "a finished todo under an unfinished one stays where it is" {
  check 'local s = screen(open("- [ ] big\n  - [x] part\n"), 40, 20) has(s, "☐ big\n  ☑ part") lacks(s, "1 done")'
}

@test "selected names the items it is nested under" {
  check '
    local b = open("# O\n- a\n    - b\n        - c\n- d\n")
    press(b, "down", "down", "down") eq(selected(b).text, "c") eq(table.concat(selected(b).under, ">"), "a>b")
    press(b, "down") eq(#selected(b).under, 0)
  '
}

@test "selected reports checkboxes and open threads" {
  check '
    local b = open(DOC)
    eq(selected(b).open, false) eq(selected(b).done, nil)
    press(b, "down", "down") eq(selected(b).open, true)
    press(b, "end", "right", "down") eq(selected(b).done, true) eq(selected(b).text, "fix build")
    press(b, "up", "up") eq(selected(b).done, false) eq(selected(b).text, "write docs")
  '
}

@test "the word open in ordinary prose is not an open thread" {
  check 'eq(selected(open("- open the file first\n")).open, false)'
}

@test "a wrapped source line belongs to the item above it" {
  check '
    local b = open("- one\n  two\n- three\n")
    eq(selected(b).text, "one two") press(b, "down") eq(selected(b).text, "three") eq(selected(b).line, 3)
  '
}

@test "an edit above keeps the selection on the same item" {
  check '
    local b = open(DOC) press(b, "down", "down", "down", "down")
    edit(b, "# Outline\n- new first\n- parser\n- cache\n") eq(selected(b).text, "cache")
  '
}

@test "when the selected item is removed, the selection stays in range" {
  check '
    local b = open(DOC) press(b, "end")
    edit(b, "- only\n") eq(selected(b).text, "only")
  '
}

@test "an unchanged file does not touch state, so nothing redraws" {
  check '
    local b = open(DOC) local writes = 0
    b.state = setmetatable({}, { __index = b.state, __newindex = function() writes = writes + 1 end })
    edit(b, DOC) eq(writes, 0)
  '
}

@test "a missing file says so, then fills in once it is written" {
  check '
    local b = open(nil) eq(selected(b).text, nil) has((screen(b, 40, 6)), "/d.md")
    press(b, "down", "up", "end", "enter")
    edit(b, "- here\n") eq(selected(b).text, "here") has((screen(b, 40, 6)), "here")
  '
}

@test "drawing shows sections, nesting and checkboxes" {
  check '
    local s = screen(open(DOC), 40, 20)
    has(s, "Outline") has(s, "\n• parser") has(s, "\n  • tokens (open)") has(s, "☐ write docs") has(s, "▸ 1 done")
    lacks(s, "#") lacks(s, "[ ]")
  '
}

@test "long items wrap under their own text" {
  check 'has((screen(open("- alpha beta gamma delta\n"), 16, 6)), "• alpha beta\n  gamma delta")'
}

@test "a short pane scrolls to keep the selection visible" {
  check '
    local lines = {} for i = 1, 40 do lines[i] = "- item" .. i end
    local b = open(table.concat(lines, "\n"))
    local s = screen(b, 30, 8) has(s, "item1\n") lacks(s, "item20")
    press(b, "end") s = screen(b, 30, 8) has(s, "item40") lacks(s, "item1\n")
    press(b, "up") has((screen(b, 30, 8)), "item40")
    press(b, "home") has((screen(b, 30, 8)), "item1\n")
  '
}

@test "a tiny pane draws without error" {
  check 'local b = open(DOC) for w = 1, 12 do for h = 1, 4 do screen(b, w, h) end end'
}

NOW='
NOW = [[
# Outline
- alpha
  - a1
- beta (now)
  - b1
    - b2
- gamma
  - g1 (open)
- delta
# Decisions
- keep
  - because
]]
function move_to(b, item) edit(b, (NOW:gsub(" %(now%)", ""):gsub("(%- " .. item .. ")\n", "%1 (now)\n"))) end
'

@test "the thread marked (now) is open and marked, and the others fold" {
  check "$NOW"'
    local s = screen(open(NOW), 40, 20)
    has(s, "• beta ◀ now\n  • b1\n    • b2") lacks(s, "(now)")
    has(s, "▸ alpha (1)") has(s, "▸ gamma (1)") has(s, "• delta") lacks(s, "a1") lacks(s, "g1")'
}

@test "a mark further down opens the whole thread it is in" {
  check "$NOW"'
    local b = open(NOW) move_to(b, "b2")
    has((screen(b, 40, 20)), "• beta\n  • b1\n    • b2 ◀ now")'
}

@test "the mark folds nothing outside its own section" {
  check "$NOW"'has((screen(open(NOW), 40, 20)), "• keep\n  • because")'
}

@test "without a mark nothing folds by itself" {
  check "$NOW"'local s = screen(open((NOW:gsub(" %(now%)", ""))), 40, 20) has(s, "a1") has(s, "b2") has(s, "g1")'
}

@test "moving the mark opens the new thread and folds the old one" {
  check "$NOW"'
    local b = open(NOW) move_to(b, "alpha")
    local s = screen(b, 40, 20) has(s, "• alpha ◀ now\n  • a1") has(s, "▸ beta (2)")'
}

@test "what was folded or unfolded by hand stays that way when the mark moves" {
  check "$NOW"'
    local b = open(NOW) press(b, "home", "down", "right") has((screen(b, 40, 20)), "a1")
    press(b, "down", "down", "left") has((screen(b, 40, 20)), "▸ beta (2) ◀ now")
    move_to(b, "gamma") has((screen(b, 40, 20)), "a1")
    move_to(b, "b1") local s = screen(b, 40, 20) has(s, "▸ beta (2) ◀ now") lacks(s, "b1") has(s, "a1")'
}

@test "a folded thread with something open inside is highlighted like an open one" {
  check "$NOW"'
    local _, styles, rows = screen(open(NOW), 40, 20)
    for y, row in ipairs(rows) do
      if row:find("gamma") then eq(styles[y].fg, "yellow") end
      if row:find("alpha") then eq(styles[y], nil) end
    end'
}

@test "the selection starts at the mark and follows it, until it is moved away" {
  check "$NOW"'
    local b = open(NOW) eq(selected(b).text, "beta") eq(selected(b).now, true)
    move_to(b, "g1 %(open%)") eq(selected(b).text, "g1 (open)")
    press(b, "end") move_to(b, "alpha") eq(selected(b).text, "because") eq(selected(b).now, false)'
}

@test "when the mark folds the selected item away, the selection goes to its thread" {
  check "$NOW"'
    local b = open(NOW) press(b, "down", "down") eq(selected(b).text, "b2")
    move_to(b, "delta") eq(selected(b).text, "beta")'
}
