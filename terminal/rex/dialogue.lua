-- DO NOT MODIFY IN PLACE. Change in agent-rig (terminal/rex/) and run install.sh,
-- then: rex config check && rex config reload

-- A live view of a /dialogue backbone file. Claude reads what chrismo points at:
--   rex block call -b BLOCK selected

local POLL_SECONDS = 1

local style = rex.tui.style
local heading  = style{ bold = true, fg = "bright_blue" }
local thread   = style{ fg = "yellow" }
local current  = style{ bold = true, fg = "bright_green" }
local dim      = style{ dim = true }
local cursor   = style{ reverse = true }

local function is_open(text)
  for tag in text:gmatch("[%(%[](.-)[%)%]]") do
    if tag:lower():match("^open%f[%A]") then return true end
  end
  return false
end

local function parse(src)
  local entries, section, above, last = {}, nil, {}, nil
  local n = 0
  for line in (src .. "\n"):gmatch("(.-)\r?\n") do
    n = n + 1
    local unmarked, marks = line:gsub("%s*%(now%)", "")
    line = unmarked
    local title = line:match("^#+%s+(.-)%s*$")
    local indent, body = line:match("^(%s*)[-*+]%s+(.-)%s*$")
    if body == nil then indent, body = line:match("^(%s*)%d+[.)]%s+(.-)%s*$") end
    if title ~= nil then
      section, above, last = title, {}, nil
      entries[#entries + 1] = { heading = true, text = title, line = n, section = title, level = 0 }
    elseif line:match("^%s*$") then
      last = nil
    elseif body == nil and last ~= nil then
      last.text = last.text .. " " .. line:match("^%s*(.-)%s*$")
      last.now = last.now or marks > 0
    else
      local width = indent and #indent or 0
      while #above > 0 and above[#above].width >= width do table.remove(above) end
      local under = {}
      for i, parent in ipairs(above) do under[i] = parent.entry.text end
      last = { text = body or line:match("^%s*(.-)%s*$"), line = n, section = section, level = #above + 1, under = under, now = marks > 0 }
      local box, rest = last.text:match("^%[([ xX])%]%s+(.*)$")
      if box ~= nil then last.done, last.text = box ~= " ", rest end
      entries[#entries + 1] = last
      above[#above + 1] = { width = width, entry = last }
    end
  end
  return entries
end

-- Moves each section's finished top-level todos, and what is under them, below a "N done" entry.
local function gather_done(entries)
  local out, finished, count, taking = {}, {}, 0, false
  local function flush()
    if count > 0 then
      out[#out + 1] = { group = true, text = count .. " done", section = finished[1].section, level = 1, line = finished[1].line }
      for _, e in ipairs(finished) do out[#out + 1] = e end
    end
    finished, count, taking = {}, 0, false
  end
  for _, e in ipairs(entries) do
    if e.heading then flush() end
    if e.level == 1 then
      taking = e.done == true
      if taking then count = count + 1 end
    end
    if taking then e.level = e.level + 1 end
    local to = taking and finished or out
    to[#to + 1] = e
  end
  flush()
  return out
end

local function key(e)
  if e.group then return (e.section or "") .. "\n\ndone" end
  return table.concat({ e.section or "", table.concat(e.under or {}, "\n"), e.heading and "" or e.text }, "\n")
end

-- The entries that aren't inside something folded. `inside` counts what an entry holds;
-- `here` and `open` are about the entry and, when it's folded, what it hides.
local function visible(self, src)
  local entries, out, hidden_below = gather_done(parse(src or "")), {}, nil
  local marked, section = false, nil
  for _, e in ipairs(entries) do
    if e.now then marked, section = true, e.section end
  end
  for i, e in ipairs(entries) do
    local holds_now, holds_open = false, false
    e.inside = 0
    while entries[i + e.inside + 1] and entries[i + e.inside + 1].level > e.level do
      e.inside = e.inside + 1
      local child = entries[i + e.inside]
      holds_now, holds_open = holds_now or child.now, holds_open or is_open(child.text)
    end
    if hidden_below ~= nil and e.level <= hidden_below then hidden_below = nil end
    if hidden_below == nil then
      e.folded = self.state.folded[key(e)]
      if e.folded == nil then
        local elsewhere = marked and e.level == 1 and e.section == section and not (e.now or holds_now)
        e.folded = e.group or elsewhere
      end
      e.folded = e.folded and e.inside > 0
      e.here = e.now or e.folded and holds_now
      e.open = is_open(e.text) or e.folded and holds_open
      if e.folded then hidden_below = e.level end
      out[#out + 1] = e
    end
  end
  return out
end

local function clamp(n, low, high) return math.max(low, math.min(n, high)) end

local function nearest(entries, text, at)
  local best
  for i, e in ipairs(entries) do
    if e.text == text and (best == nil or math.abs(i - at) < math.abs(best - at)) then best = i end
  end
  return best
end

local function reselect(old, new, at)
  local was = old[at]
  if was == nil or was.here then
    for i, e in ipairs(new) do
      if e.here then return i end
    end
  end
  local best = was and nearest(new, was.text, at)
  for i = #(was and was.under or {}), 1, -1 do best = best or nearest(new, was.under[i], at) end
  return best or clamp(at, 1, math.max(#new, 1))
end

local function refresh(self)
  local got = rex.exec({ "cat", self.options.path })
  local src = got ~= nil and got.ok and got.stdout or nil
  if src == self.state.src then return end
  self.state.at = reselect(visible(self, self.state.src), visible(self, src), self.state.at)
  self.state.src = src
end

local function go(to)
  return function(self)
    self.state.copied = false
    local count = #visible(self, self.state.src)
    self.state.at = clamp(to(self.state.at, count), 1, math.max(count, 1))
  end
end

local function fold(self, e, folded)
  local all = {}
  for k, v in pairs(self.state.folded) do all[k] = v end
  all[key(e)] = folded
  self.state.folded = all
end

local function fold_or_go_up(self)
  local entries, at = visible(self, self.state.src), self.state.at
  local e = entries[at]
  if e == nil then return end
  if e.inside > 0 and not e.folded then return fold(self, e, true) end
  for i = at - 1, 1, -1 do
    if entries[i].level < e.level then
      self.state.at = i
      return
    end
  end
end

local function unfold(self)
  local e = visible(self, self.state.src)[self.state.at]
  if e ~= nil and e.folded then fold(self, e, false) end
end

local function copy_and_return(self)
  local e = visible(self, self.state.src)[self.state.at]
  if e == nil then return end
  if e.group then return fold(self, e, not e.folded) end
  self:copy(e.text)
  -- The app ignores a copy from a pane that has already lost focus.
  self:after(0.2, function()
    local went = self.options.agent and rex.session.focus_block{ block_id = self.options.agent }
    self.state.copied = not went
  end)
end

local function layout(entries, width)
  local rows = {}
  for item, e in ipairs(entries) do
    local mark = e.folded and "▸ " or e.group and "▾ " or e.heading and ""
      or e.done == nil and "• " or e.done and "☑ " or "☐ "
    local text = e.folded and not e.group and ("%s (%d)"):format(e.text, e.inside) or e.text
    if e.here then text = text .. " ◀ now" end
    local look = e.heading and heading or e.here and current or e.open and thread or (e.done or e.group) and dim or nil
    local pad = ("  "):rep(e.level - 1)
    local hang = (" "):rep(rex.text.width(mark))
    if e.heading and #rows > 0 then rows[#rows + 1] = { text = "" } end
    for i, part in ipairs(rex.text.wrap(text, math.max(width - #pad - #hang, 1))) do
      rows[#rows + 1] = { text = pad .. (i == 1 and mark or hang) .. part, style = look, item = item }
    end
  end
  return rows
end

local function scroll(rows, at, top, height)
  local first, last
  for i, row in ipairs(rows) do
    if row.item == at then first, last = first or i, i end
  end
  if first ~= nil then
    if last > top + height then top = last - height end
    if first <= top then top = first - 1 end
  end
  return clamp(top, 0, math.max(#rows - height, 0))
end

rex.block_type{
  name        = "org.clabs.dialogue.outline",
  title       = "Dialogue Outline",
  description = "Shows a /dialogue backbone file as it changes, and tells Claude which item is selected.",
  options     = { path = "string", agent = "string?" }, -- agent: the pane Enter returns to.

  create = function(self)
    self.state.at, self.state.folded = 1, {}
    self:set_title("outline")
    refresh(self)
    self:every(POLL_SECONDS, function() refresh(self) end)
  end,

  draw = function(self, frame)
    local width, height = frame.width, frame.height
    if self.state.src == nil then
      frame:print(1, 1, dim(rex.text.truncate("Waiting for " .. self.options.path, width)))
      return
    end
    local rows = layout(visible(self, self.state.src), width)
    if self.state.copied then
      frame:print(1, height, dim(rex.text.truncate("copied", width)))
      height = math.max(height - 1, 1)
    end
    self.top = scroll(rows, self.state.at, self.top or 0, height)
    for y = 1, height do
      local row = rows[self.top + y]
      if row == nil then break end
      local text = rex.text.truncate(row.text, width)
      if row.item ~= nil and row.item == self.state.at then
        frame:print(1, y, cursor(rex.text.pad(text, width)))
      else
        frame:print(1, y, row.style and row.style(text) or text)
      end
    end
  end,

  keys = {
    up       = go(function(at) return at - 1 end),
    down     = go(function(at) return at + 1 end),
    left     = fold_or_go_up,
    right    = unfold,
    enter    = copy_and_return,
    pageup   = go(function(at) return at - 10 end),
    pagedown = go(function(at) return at + 10 end),
    home     = go(function() return 1 end),
    ["end"]  = go(function(_, count) return count end),
  },

  methods = {
    selected = {
      description = "Return the selected item or section: its text, section, line number, and the items it is nested under.",
      run = function(self)
        local e = visible(self, self.state.src)[self.state.at]
        if e == nil then return { path = self.options.path } end
        return {
          path = self.options.path, line = e.line, section = e.section, text = e.text,
          under = e.under or {}, done = e.done, open = is_open(e.text), now = e.now or false,
        }
      end,
    },
  },
}
