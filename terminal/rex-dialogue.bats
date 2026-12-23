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
dofile(file)

function open(md)
  files["/d.md"] = md
  local b = { options = { path = "/d.md" }, state = {}, ticks = {} }
  function b:every(_, fn) self.ticks[#self.ticks + 1] = fn end
  function b:set_title(t) self.title = t end
  def.create(b)
  return b
end
function edit(b, md) files["/d.md"] = md for _, fn in ipairs(b.ticks) do fn(b) end end
function press(b, ...) for _, k in ipairs({ ... }) do def.keys[k](b) end end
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

@test "the first item is selected, not the heading" {
  check 'local s = selected(open(DOC)) eq(s.text, "parser") eq(s.section, "Outline") eq(s.line, 2)'
}

@test "down skips headings and stops at the end" {
  check '
    local b = open(DOC)
    press(b, "down", "down", "down") eq(selected(b).text, "cache")
    press(b, "down") eq(selected(b).text, "keep it stateless") eq(selected(b).section, "Decisions")
    for _ = 1, 20 do press(b, "down") end
    eq(selected(b).text, "fix build")
  '
}

@test "up stops at the first item" {
  check 'local b = open(DOC) press(b, "up", "up") eq(selected(b).text, "parser")'
}

@test "home and end jump to the ends" {
  check 'local b = open(DOC) press(b, "end") eq(selected(b).text, "fix build") press(b, "home") eq(selected(b).text, "parser")'
}

@test "selected names the items it is nested under" {
  check '
    local b = open("# O\n- a\n    - b\n        - c\n- d\n")
    press(b, "down", "down") eq(selected(b).text, "c") eq(table.concat(selected(b).under, ">"), "a>b")
    press(b, "down") eq(#selected(b).under, 0)
  '
}

@test "selected reports checkboxes and open threads" {
  check '
    local b = open(DOC)
    eq(selected(b).open, false) eq(selected(b).done, nil)
    press(b, "down") eq(selected(b).open, true)
    press(b, "end") eq(selected(b).done, true)
    press(b, "up") eq(selected(b).done, false) eq(selected(b).text, "write docs")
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
    local b = open(DOC) press(b, "down", "down", "down")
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
    press(b, "down", "up", "end")
    edit(b, "- here\n") eq(selected(b).text, "here") has((screen(b, 40, 6)), "here")
  '
}

@test "drawing shows sections, nesting and checkboxes" {
  check '
    local s = screen(open(DOC), 40, 20)
    has(s, "Outline") has(s, "\n• parser") has(s, "\n  • tokens (open)") has(s, "☐ write docs") has(s, "☑ fix build")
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
