-- DO NOT MODIFY IN PLACE. Change in agent-rig (terminal/rex/) and run install.sh,
-- then: rex config check && rex config reload

-- A live view of a /dialogue backbone file. Claude reads what chrismo points at:
--   rex block call -b BLOCK selected

local POLL_SECONDS = 1

local style = rex.tui.style
local heading  = style{ bold = true, fg = "bright_blue" }
local thread   = style{ fg = "yellow" }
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
    local title = line:match("^#+%s+(.-)%s*$")
    local indent, body = line:match("^(%s*)[-*+]%s+(.-)%s*$")
    if body == nil then indent, body = line:match("^(%s*)%d+[.)]%s+(.-)%s*$") end
    if title ~= nil then
      section, above, last = title, {}, nil
      entries[#entries + 1] = { heading = true, text = title, line = n }
    elseif line:match("^%s*$") then
      last = nil
    elseif body == nil and last ~= nil then
      last.text = last.text .. " " .. line:match("^%s*(.-)%s*$")
    else
      local width = indent and #indent or 0
      while #above > 0 and above[#above].width >= width do table.remove(above) end
      local under = {}
      for i, parent in ipairs(above) do under[i] = parent.entry.text end
      last = { text = body or line:match("^%s*(.-)%s*$"), line = n, section = section, depth = #above, under = under }
      local box, rest = last.text:match("^%[([ xX])%]%s+(.*)$")
      if box ~= nil then last.done, last.text = box ~= " ", rest end
      entries[#entries + 1] = last
      above[#above + 1] = { width = width, entry = last }
    end
  end
  return entries
end

local function items(src)
  local out = {}
  for _, e in ipairs(parse(src or "")) do
    if not e.heading then out[#out + 1] = e end
  end
  return out
end

local function clamp(n, low, high) return math.max(low, math.min(n, high)) end

local function reselect(old, new, at)
  local was = old[at]
  local best
  for i, e in ipairs(new) do
    if was ~= nil and e.text == was.text
        and (best == nil or math.abs(i - at) < math.abs(best - at)) then
      best = i
    end
  end
  return best or clamp(at, 1, math.max(#new, 1))
end

local function refresh(self)
  local got = rex.exec({ "cat", self.options.path })
  local src = got ~= nil and got.ok and got.stdout or nil
  if src == self.state.src then return end
  self.state.at = reselect(items(self.state.src), items(src), self.state.at)
  self.state.src = src
end

local function go(to)
  return function(self)
    local count = #items(self.state.src)
    self.state.at = clamp(to(self.state.at, count), 1, math.max(count, 1))
  end
end

local function layout(src, width)
  local rows, item = {}, 0
  for _, e in ipairs(parse(src)) do
    if e.heading then
      if #rows > 0 then rows[#rows + 1] = { text = "" } end
      rows[#rows + 1] = { text = e.text, style = heading }
    else
      item = item + 1
      local mark = e.done == nil and "• " or e.done and "☑ " or "☐ "
      local pad = ("  "):rep(e.depth)
      local look = is_open(e.text) and thread or e.done and dim or nil
      for i, part in ipairs(rex.text.wrap(e.text, math.max(width - #pad - 2, 1))) do
        rows[#rows + 1] = { text = pad .. (i == 1 and mark or "  ") .. part, style = look, item = item }
      end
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
    if at == 1 then first = 1 end -- The heading above it can't be selected.
    if last > top + height then top = last - height end
    if first <= top then top = first - 1 end
  end
  return clamp(top, 0, math.max(#rows - height, 0))
end

rex.block_type{
  name        = "org.clabs.dialogue.outline",
  title       = "Dialogue Outline",
  description = "Shows a /dialogue backbone file as it changes, and tells Claude which item is selected.",
  options     = { path = "string" },

  create = function(self)
    self.state.at = 1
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
    local rows = layout(self.state.src, width)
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
    pageup   = go(function(at) return at - 10 end),
    pagedown = go(function(at) return at + 10 end),
    home     = go(function() return 1 end),
    ["end"]  = go(function(_, count) return count end),
  },

  methods = {
    selected = {
      description = "Return the selected item: its text, section, line number, and the items it is nested under.",
      run = function(self)
        local e = items(self.state.src)[self.state.at]
        if e == nil then return { path = self.options.path } end
        return {
          path = self.options.path, line = e.line, section = e.section, text = e.text,
          under = e.under, done = e.done, open = is_open(e.text),
        }
      end,
    },
  },
}
