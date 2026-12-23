#!/usr/bin/env bats

# Loads kaomoji.lua against a stub rex that runs the real bin/kaomoji, opens a
# block, then runs the Lua in $1. KAOMOJI replaces the command.
picker() {
  run lua - "$BATS_TEST_DIRNAME/rex" "${KAOMOJI:-$BATS_TEST_DIRNAME/../bin/kaomoji}" "$1" <<'LUA'
local dir, kaomoji, assertions = arg[1], arg[2], arg[3]

local def
rex = {
  block_type = function(d) def = d end,
  tui = {
    style = function(fields)
      return setmetatable(fields, { __call = function(_, text) return text end })
    end,
    -- Like Rex: key returns whether the field used the key.
    field = function(f)
      f.text = f.text or ""
      function f:key(ev)
        if ev.key == "backspace" then self.text = self.text:sub(1, -2) return true end
        if ev.text then self.text = self.text .. ev.text end
        return ev.text ~= nil
      end
      function f:insert(text) self.text = self.text .. text end
      return f
    end,
  },
  text = { width = function(s) return #s end },
  -- Like Rex: a missing program is nil and a message, a failing one is ok = false.
  -- A server started by launchd finds kaomoji only on the login shell's PATH.
  exec = setmetatable({ login_path = function() return "<login path>" end }, { __call = function(_, argv, opts)
    assert(argv[1] == "kaomoji", argv[1])
    loading = screen() -- Like Rex: a block is drawn while create waits here.
    assert(opts and opts.env and opts.env.PATH == "<login path>", "kaomoji run without the login PATH")
    local err = os.tmpname()
    local p = io.popen("'" .. kaomoji .. "' " .. table.concat(argv, " ", 2) .. " 2>" .. err)
    local out = p:read("a")
    local ok, _, code = p:close()
    local f = io.open(err); local stderr = f:read("a"); f:close(); os.remove(err)
    if code == 127 then return nil, "kaomoji: executable file not found in PATH" end
    return { ok = ok or false, code = code, stdout = out, stderr = stderr }
  end }),
}
dofile(dir .. "/kaomoji.lua")

-- Like Rex, a key that keys does not bind goes to key.
function press(...)
  for _, k in ipairs({ ... }) do
    if def.keys[k] then def.keys[k](block) else def.key(block, { key = k, text = #k == 1 and k or nil }) end
  end
end
function type_text(text) for c in text:gmatch(".") do press(c) end end
function paste(text) def.on.paste(block, { text = text }) end
function moods() return table.concat(screen().lists[1].items, " ") end
function selected() return def.methods.selected.run(block, {}) end

-- What draw puts on screen: every list, and all other text.
function screen()
  local s = { lists = {}, text = "" }
  local frame = { width = 80, height = 24 }
  local function add(text) s.text = s.text .. tostring(text) .. "\n" end
  local function cut() return frame, frame end
  frame.cut_left, frame.cut_right, frame.cut_top, frame.cut_bottom = cut, cut, cut, cut
  function frame:list(l) s.lists[#s.lists + 1] = l end
  -- Like Rex, coordinates start at 1 and print takes one line: Rex silently
  -- clips a 0, and draws a newline as a replacement character.
  function frame:print(x, y, text)
    assert(x >= 1 and y >= 1, "print at " .. x .. "," .. y)
    assert(not tostring(text):find("\n"), "newline in " .. tostring(text))
    add(text)
  end
  function frame:field(f) add(f.text) end
  function frame:hints(hints) for _, h in ipairs(hints) do add(h.key .. " " .. h.label) end end
  def.draw(block, frame)
  return s
end

copied = {}
closed = false
block = {
  state = {},
  options = { close_after_copy = os.getenv("POPUP") and true or nil },
  copy = function(_, text) assert(not closed, "copy after close") copied[#copied + 1] = text end,
  redraw = function() end,
  after = function(_, _, fn) fn() end,
  close = function() closed = true end,
}
def.create(block)

function eq(got, want) assert(got == want, "got " .. tostring(got) .. ", want " .. tostring(want)) end
function lines(args)
  local t = {}
  for l in io.popen("'" .. kaomoji .. "' " .. args):lines() do t[#t + 1] = l end
  return t
end

assert(load(assertions))()
LUA
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "lists every mood, and the first mood's faces, as bin/kaomoji has them" {
  picker '
    local names, s = lines("names"), screen()
    eq(#s.lists, 2)
    eq(table.concat(s.lists[1].items, "\n"), table.concat(names, "\n"))
    eq(table.concat(s.lists[2].items, "\n"), table.concat(lines("faces " .. names[1]), "\n"))'
}

@test "every mood shows its own faces" {
  picker '
    for _, name in ipairs(lines("names")) do
      eq(selected().mood, name)
      eq(table.concat(screen().lists[2].items, "\n"), table.concat(lines("faces " .. name), "\n"))
      press("down")
    end'
}

@test "up and down stop at both ends" {
  picker '
    local names = lines("names")
    press("up") eq(selected().mood, names[1])
    for _ = 1, #names + 5 do press("down") end
    eq(selected().mood, names[#names])
    press("up") eq(selected().mood, names[#names - 1])'
}

@test "right moves to the faces, left back to the moods" {
  picker '
    local names = lines("names")
    local faces = lines("faces " .. names[1])
    press("right", "down")
    eq(selected().mood, names[1]) eq(selected().face, faces[2])
    press("left", "down")
    eq(selected().mood, names[2])'
}

@test "tab switches columns" {
  picker '
    local faces = lines("faces " .. lines("names")[1])
    press("tab", "down") eq(selected().face, faces[2])
    press("tab", "down") eq(selected().mood, lines("names")[2])'
}

@test "a new mood starts at its first face" {
  picker '
    press("right", "down", "down", "left", "down")
    eq(selected().face, lines("faces " .. lines("names")[2])[1])'
}

@test "the highlights follow the selection" {
  picker '
    press("down", "down", "right", "down")
    local s = screen()
    eq(s.lists[1].selected, 3) eq(s.lists[2].selected, 2)'
}

@test "enter copies the highlighted face exactly, and says so until the next move" {
  picker '
    press("right", "down")
    assert(not screen().text:find("copied"), "says copied before copying")
    press("enter")
    eq(#copied, 1) eq(copied[1], selected().face)
    assert(screen().text:find("copied " .. copied[1], 1, true), "no copied message")
    press("down")
    assert(not screen().text:find("copied"), "copied message outlived the move")'
}

@test "enter from the moods column copies the highlighted face too" {
  picker '
    press("down", "enter")
    eq(copied[1], lines("faces " .. lines("names")[2])[1])'
}

@test "without kaomoji it shows why, and the keys do nothing" {
  KAOMOJI=/nonexistent/kaomoji picker '
    assert(screen().text:find("not found"), screen().text)
    press("down", "right", "down", "left", "tab", "a", "escape", "enter") paste("x")
    eq(#copied, 0) eq(selected().face, nil)'
}

@test "when kaomoji fails it shows its stderr" {
  printf '#!/bin/sh\necho "needs bash 4+" >&2\nexit 1\n' > "$BATS_TEST_TMPDIR/kaomoji"
  chmod +x "$BATS_TEST_TMPDIR/kaomoji"
  KAOMOJI="$BATS_TEST_TMPDIR/kaomoji" picker '
    assert(screen().text:find("needs bash 4+", 1, true), screen().text)'
}

@test "while kaomoji runs it draws without a false no match" {
  picker 'assert(loading, "never drawn") assert(not loading.text:find("no match"), loading.text)'
}

@test "typing narrows the moods and highlights the first match" {
  picker '
    press("down", "down", "right", "down")
    type_text("table")
    eq(moods(), "table-flip table-unflip")
    eq(selected().mood, "table-flip")
    eq(selected().face, lines("faces table-flip")[1])
    press("down") eq(selected().mood, "table-unflip")
    press("down") eq(selected().mood, "table-unflip")'
}

@test "typing matches letters in order, like fzf, and ignores case and spaces" {
  picker '
    type_text("tbun") eq(moods(), "table-unflip")
    press("escape") type_text("Table UN") eq(moods(), "table-unflip")'
}

@test "every alias finds its mood first" {
  picker '
    for _, line in ipairs(lines("synonyms")) do
      local alias, mood = line:match("^(%S+) (%S+)$")
      type_text(alias)
      eq(alias .. " " .. tostring(selected().mood), alias .. " " .. mood)
      press("escape")
    end'
}

@test "every mood name finds itself first" {
  picker '
    for _, name in ipairs(lines("names")) do
      type_text(name) eq(selected().mood, name) press("escape")
    end'
}

@test "punctuation in the query is not a Lua pattern" {
  picker '
    type_text("%") eq(moods(), "")
    press("escape") type_text(".") eq(moods(), "")'
}

@test "backspace widens again, and escape clears" {
  picker '
    local all = moods()
    type_text("ragx") eq(moods(), "")
    press("backspace") eq(selected().mood, "rage")
    press("escape") eq(moods(), all) eq(selected().mood, lines("names")[1])'
}

@test "with no match, moving and enter do nothing" {
  picker '
    type_text("qqq") eq(moods(), "")
    press("down", "right", "down", "enter", "up")
    eq(#copied, 0) eq(selected().face, nil)
    assert(screen().text:find("no match"), screen().text)'
}

@test "typing from the faces column goes back to the moods" {
  picker '
    press("right") type_text("table") press("down")
    eq(selected().mood, "table-unflip")'
}

@test "enter copies from the narrowed list, and typing ends the copied message" {
  picker '
    type_text("mad") press("enter")
    eq(copied[1], lines("faces rage")[1])
    assert(screen().text:find("copied", 1, true), "no copied message")
    press("backspace")
    assert(not screen().text:find("copied"), "copied message outlived the edit")'
}

@test "a key that edits nothing keeps the selection" {
  picker '
    press("down", "right", "down") local before = selected().face
    press("f5") eq(selected().face, before)'
}

@test "paste goes into the query" {
  picker 'paste("shrug") eq(selected().mood, "shrug")'
}

@test "ctrl-n and ctrl-p move, like fzf" {
  picker '
    local names = lines("names")
    press("ctrl+n", "ctrl+n", "ctrl+p") eq(selected().mood, names[2])'
}

@test "opened by hand, neither enter nor escape closes it" {
  picker 'press("enter", "escape", "escape") eq(#copied, 1) eq(closed, false)'
}

@test "with close_after_copy, enter copies and then closes" {
  POPUP=1 picker 'type_text("mad") press("enter") eq(copied[1], lines("faces rage")[1]) eq(closed, true)'
}

@test "with close_after_copy, enter on no match keeps it open" {
  POPUP=1 picker 'type_text("qqq") press("enter") eq(#copied, 0) eq(closed, false)'
}

@test "with close_after_copy, escape clears the query first, then closes without copying" {
  POPUP=1 picker '
    type_text("mad") press("escape") eq(closed, false) eq(selected().query, "")
    press("escape") eq(closed, true) eq(#copied, 0)'
}

@test "opt-cmd b then k opens a picker that closes itself, beside the focused pane" {
  run lua - "$BATS_TEST_DIRNAME/rex" <<'LUA'
local dir = arg[1]
package.path = dir .. "/?.lua;" .. package.path
local actions, bindings, split = {}, {}, nil
rex = {
  bind = function(key, action, args) bindings[key] = { action = action, args = args } end,
  action = function(def) actions[def.name] = def end,
  mode = function() end,
  set = function() end,
  plugin = function() end,
  match = {},
  session = { new_split = function(a) split = a return {} end },
}
dofile(dir .. "/init.lua")
local b = assert(bindings["alt+cmd+b>k"], "unbound")
actions[b.action].run({ block_id = "A", session_id = "s1" }, b.args or {})
assert(split.anchor_id == "A" and split.focus == true, "wrong place or focus")
assert(split.layout.block.options.close_after_copy == true, "would stay open")
local f = io.open(dir .. "/kaomoji.lua"):read("a")
assert(f:find('name = "' .. split.layout.block.flavor .. '"', 1, true), "no such block: " .. split.layout.block.flavor)
rex.session.new_split = function() return nil, "no room" end
local ok, err = pcall(actions[b.action].run, { block_id = "A" }, {})
assert(not ok and err == "no room", "failure is silent")
LUA
  echo "$output"
  [ "$status" -eq 0 ]
}
