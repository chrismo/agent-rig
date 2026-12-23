#!/usr/bin/env bats

# Loads usage.lua against a stub rex whose agent-usage prints $USAGE, then runs
# the Lua assertions in $1.
check() {
  run lua - "$BATS_TEST_DIRNAME/rex/usage.lua" "$1" <<'LUA'
local file, assertions = arg[1], arg[2]
local len = utf8.len
result = { ok = true, stdout = [[
day	2026-12-17	Thu	0.0000
day	2026-12-18	Fri	10.0000
day	2026-12-19	Sat	0.0000
day	2026-12-20	Sun	0.0000
day	2026-12-21	Mon	40.0000
day	2026-12-22	Tue	0.0000
day	2026-12-23	Wed	20.0000
session	15.0000	15.0000	claude	app	fix-login	aaaaaaaa-1
session	5.0000	45.0000	pi	home		bbbbbbbb-2
session	0.0000	10.0000	claude	music	repo-org	cccccccc-3
]], stderr = "" }
rex = {
  block_type = function(d) def = d end,
  exec = setmetatable({ login_path = function() return "<login path>" end }, { __call = function(_, argv, opts)
    assert(argv[1] == "agent-usage" and #argv == 1, table.concat(argv, " "))
    assert(opts.env.PATH == "<login path>", "run without the login PATH")
    if loading == nil then loading = screen(block, 60, 20) end -- Rex draws while create waits here.
    return result, failure
  end }),
  text = {
    width = function(s) return len(s) end,
    pad = function(s, w) return s .. (" "):rep(w - len(s)) end,
    truncate = function(s, w) return s:sub(1, (utf8.offset(s, w + 1) or #s + 1) - 1) end,
  },
  tui = { style = function(s) return function(text) return { text = text, style = s } end end },
}
os.date, os.time = nil, nil -- Rex's os.date gives the wrong weekday.
dofile(file)

function screen(b, w, h)
  local rows, styles = {}, {}
  for y = 1, h do rows[y] = "" end
  local frame = { width = w, height = h }
  -- Rex counts cells from 1, and clips row or column 0 without an error.
  function frame:print(x, y, s)
    assert(x >= 1 and y >= 1 and y <= h, "drew outside the pane at " .. x .. "," .. y)
    local text = type(s) == "table" and s.text or s
    assert(not text:find("\n"), "newline in " .. text)
    assert(x - 1 + len(text) <= w, "drew past the right edge: " .. text)
    rows[y] = rows[y] .. (" "):rep(x - 1 - len(rows[y])) .. text
    if type(s) == "table" then styles[y] = s.style end
  end
  def.draw(b, frame)
  return table.concat(rows, "\n"), rows, styles
end
function open(options)
  block = { options = options or {}, state = {}, ticks = {} }
  function block:every(_, fn) self.ticks[#self.ticks + 1] = fn end
  function block:close() self.closed = true end
  function block:redraw() self.drawn = self.usage end
  def.create(block)
  return block
end
function press(b, ...) for _, k in ipairs({ ... }) do def.keys[k](b) end end
function selected(b) return def.methods.selected.run(b) end
function eq(got, want) assert(got == want, "got " .. tostring(got) .. ", want " .. tostring(want)) end
function has(s, sub) assert(s:find(sub, 1, true), "missing '" .. sub .. "' in:\n" .. s) end
function lacks(s, sub) assert(not s:find(sub, 1, true), "unexpected '" .. sub .. "' in:\n" .. s) end
function row(rows, sub) for i, r in ipairs(rows) do if r:find(sub, 1, true) then return i, r end end error("no row with " .. sub) end
function count(s, sub) return select(2, s:gsub(sub, "")) end
assert(load(assertions))()
LUA
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "shows today and the week's total" {
  check 'local s = screen(open(), 60, 20) has(s, "today $20.00") has(s, "7 days $70.00")'
}

@test "every day has a bar, longest for the biggest day, none for an empty one" {
  check '
    local _, rows = screen(open(), 60, 20)
    local _, mon = row(rows, "Mon 21") local _, wed = row(rows, "Wed 23") local _, thu = row(rows, "Thu 17")
    has(mon, "$40.00") has(wed, "$20.00")
    eq(count(mon, "█"), 2 * count(wed, "█")) eq(count(thu, "█"), 0)'
}

@test "sessions are ranked by today, and the ones idle today are left out" {
  check '
    local s, rows = screen(open(), 60, 20)
    assert(row(rows, "fix-login") < row(rows, "bbbbbbbb"), s)
    has(s, "$15.00") has(s, "app") lacks(s, "repo-org")'
}

@test "tab ranks by the week instead, and back" {
  check '
    local b = open() press(b, "tab")
    local s, rows = screen(b, 60, 20)
    assert(row(rows, "bbbbbbbb") < row(rows, "fix-login"), s) has(s, "repo-org") has(s, "$45.00")
    press(b, "tab") lacks(screen(b, 60, 20), "repo-org")'
}

@test "pi sessions are marked, and the period is split between the two" {
  check '
    local b = open() local s, rows = screen(b, 60, 20)
    local _, pi = row(rows, "bbbbbbbb") local _, claude = row(rows, "fix-login")
    has(pi, " pi ") lacks(claude, " pi ")
    has(s, "claude $15.00 · pi $5.00") eq(selected(b).tool, "claude")
    press(b, "tab") has(screen(b, 60, 20), "claude $25.00 · pi $45.00")'
}

@test "without pi there is no split and no gap where the mark would be" {
  check '
    result.stdout = result.stdout:gsub("\tpi\t", "\tclaude\t")
    local s = screen(open(), 60, 20) lacks(s, "·  pi") lacks(s, "claude $") has(s, "$15.00  app ")'
}

@test "up and down select a session and stop at both ends" {
  check '
    local b = open()
    press(b, "up") eq(selected(b).name, "fix-login") eq(selected(b).session_id, "aaaaaaaa-1")
    press(b, "down", "down", "down") eq(selected(b).session_id, "bbbbbbbb-2")
    eq(selected(b).today, 5) eq(selected(b).week, 45) eq(selected(b).project, "home")'
}

@test "the selected session is highlighted, and stays in view in a short pane" {
  check '
    local b = open() press(b, "tab", "down", "down")
    local s, rows, styles = screen(b, 60, 13)
    eq(styles[row(rows, "repo-org")].reverse, true)'
}

@test "a refresh keeps the selected session" {
  check '
    local b = open() press(b, "down")
    result.stdout = result.stdout:gsub("5.0000\t45", "50.0000\t90", 1)
    for _, tick in ipairs(b.ticks) do tick(b) end
    eq(selected(b).session_id, "bbbbbbbb-2") eq(selected(b).today, 50)'
}

@test "it redraws once the numbers arrive, at the start and on a refresh" {
  check '
    local b = open() assert(b.drawn, "not redrawn after loading")
    b.drawn = nil
    for _, tick in ipairs(b.ticks) do tick(b) end
    assert(b.drawn, "not redrawn after a refresh")'
}

@test "a narrow pane loses nothing past the edge" {
  check 'for w = 20, 60 do screen(open(), w, 20) end'
}

@test "a model without a price is named" {
  check 'result.stdout = result.stdout .. "unpriced\tclaude-next-9\t12\n" has(screen(open(), 60, 20), "no price for claude-next-9")'
}

@test "says it is loading, not that nothing was spent" {
  check 'open() has(loading, "Adding up") lacks(loading, "$")'
}

@test "without agent-usage it shows why, and the keys do nothing" {
  check '
    result, failure = nil, "agent-usage: not found"
    local b = open() press(b, "down", "up", "tab")
    has(screen(b, 60, 20), "not found") eq(selected(b).error, "agent-usage: not found")'
}

@test "when agent-usage fails it shows the last line of its stderr" {
  check 'result = { ok = false, stdout = "", stderr = "Traceback:\n  x\nValueError: bad\n" } has(screen(open(), 60, 20), "ValueError: bad")'
}

@test "escape closes it" {
  check 'local b = open() press(b, "escape") eq(b.closed, true)'
}

@test "opt-cmd b then u opens it beside the focused pane" {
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
local b = assert(bindings["alt+cmd+b>u"], "unbound")
actions[b.action].run({ block_id = "A" }, b.args or {})
assert(split.anchor_id == "A" and split.focus == true, "wrong place or focus")
local f = io.open(dir .. "/usage.lua"):read("a")
assert(f:find('"' .. split.layout.block.flavor .. '"', 1, true), "no such block: " .. split.layout.block.flavor)
LUA
  echo "$output"
  [ "$status" -eq 0 ]
}
