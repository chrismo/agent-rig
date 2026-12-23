-- DO NOT MODIFY IN PLACE. Change in agent-rig (terminal/rex/) and run install.sh,
-- then: rex config check && rex config reload

-- What Claude and pi used today and this week, and which sessions used it.
-- The numbers come from bin/agent-usage. ⌥⌘B then U opens it.

local REFRESH_SECONDS = 60
local BAR_CELLS = 20

local style = rex.tui.style
local heading = style{ bold = true, fg = "bright_blue" }
local bar     = style{ fg = "green" }
local warning = style{ fg = "yellow" }
local dim     = style{ dim = true }
local cursor  = style{ reverse = true }

local function load_usage()
  local result, err = rex.exec({ "agent-usage" }, { env = { PATH = rex.exec.login_path() } })
  if not result then return nil, err end
  if not result.ok then return nil, result.stderr:match("([^\n]*)%s*$") end
  local usage = { days = {}, sessions = {}, unpriced = {}, week = 0 }
  for line in result.stdout:gmatch("[^\n]+") do
    local f = {}
    for field in (line .. "\t"):gmatch("(.-)\t") do f[#f + 1] = field end
    if f[1] == "day" then
      usage.days[#usage.days + 1] = { label = f[3] .. " " .. f[2]:sub(-2), cost = tonumber(f[4]) }
      usage.week = usage.week + tonumber(f[4])
    elseif f[1] == "session" then
      usage.sessions[#usage.sessions + 1] = {
        today = tonumber(f[2]), week = tonumber(f[3]), tool = f[4], project = f[5], name = f[6], session_id = f[7],
      }
    elseif f[1] == "unpriced" then
      usage.unpriced[#usage.unpriced + 1] = f[2]
    end
  end
  return usage
end

local function refresh(self)
  self.usage, self.state.error = load_usage()
  self:redraw()
end

local function ranked(self)
  local by, rows = self.state.by, {}
  for _, s in ipairs(self.usage and self.usage.sessions or {}) do
    if s[by] > 0 then rows[#rows + 1] = s end
  end
  table.sort(rows, function(a, b)
    if a[by] ~= b[by] then return a[by] > b[by] end
    return a.session_id < b.session_id
  end)
  return rows
end

local function position(self, rows)
  for i, s in ipairs(rows) do
    if s.session_id == self.state.session_id then return i end
  end
  return 1
end

local function move(n)
  return function(self)
    local rows = ranked(self)
    local s = rows[math.max(1, math.min(#rows, position(self, rows) + n))]
    self.state.session_id = s and s.session_id
  end
end

local function dollars(n) return ("$%.2f"):format(n) end

rex.block_type{
  name        = "org.clabs.agent.usage",
  title       = "Agent Usage",
  description = "What Claude and pi used today and over seven days, by session, at API prices",

  create = function(self)
    self.state.by = "today"
    self:every(REFRESH_SECONDS, function() refresh(self) end)
    refresh(self)
  end,

  draw = function(self, frame)
    local width, height = frame.width, frame.height
    local function put(y, text, look)
      if y > height then return end
      text = rex.text.truncate(text, width)
      frame:print(1, y, look and look(text) or text)
    end

    local usage = self.usage
    if self.state.error then return put(1, self.state.error) end
    if not usage then return put(1, "Adding up the week…", dim) end

    put(1, ("today %s   7 days %s"):format(dollars(usage.days[#usage.days].cost), dollars(usage.week)), heading)
    if #usage.unpriced > 0 then put(2, "no price for " .. table.concat(usage.unpriced, ", "), warning) end

    local most, y = 0, 2
    for _, day in ipairs(usage.days) do most = math.max(most, day.cost) end
    local cells = math.max(0, math.min(BAR_CELLS, width - 17))
    for _, day in ipairs(usage.days) do
      y = y + 1
      local filled = most > 0 and math.floor(day.cost / most * cells + 0.5) or 0
      put(y, day.label .. " " .. rex.text.pad(("█"):rep(filled), cells) .. (" %9s"):format(dollars(day.cost)), bar)
    end

    y = y + 2
    local by = self.state.by
    local rows = ranked(self)
    local spent = { claude = 0, pi = 0 }
    for _, s in ipairs(rows) do spent[s.tool] = spent[s.tool] + s[by] end
    local split = spent.pi > 0 and ("   claude %s · pi %s"):format(dollars(spent.claude), dollars(spent.pi)) or ""
    put(y, (by == "today" and "today, by session" or "7 days, by session") .. split, heading)
    local at, room = position(self, rows), math.max(height - y - 1, 1)
    local top = math.max(0, at - room)
    local project_width = 0
    for _, s in ipairs(rows) do project_width = math.max(project_width, rex.text.width(s.project)) end
    for i = top + 1, math.min(#rows, top + room) do
      local s = rows[i]
      local name = s.name ~= "" and s.name or s.session_id:sub(1, 8)
      local tool = spent.pi == 0 and "" or s.tool == "pi" and "pi  " or "    "
      local text = ("%9s  %s%s  %s"):format(dollars(s[by]), tool, rex.text.pad(s.project, project_width), name)
      put(y + i - top, text, i == at and cursor or nil)
    end

    if height > y + 1 then
      put(height, (by == "today" and "tab 7 days" or "tab today") .. " · esc close · API prices, not a bill", dim)
    end
  end,

  keys = {
    up     = move(-1),
    down   = move(1),
    tab    = function(self) self.state.by = self.state.by == "today" and "week" or "today" end,
    escape = function(self) self:close() end,
  },

  methods = {
    selected = {
      description = "Return the selected session: its ID, name, project, tool (claude or pi), and what it cost today and this week",
      run = function(self)
        if self.state.error then return { error = self.state.error } end
        local rows = ranked(self)
        return rows[position(self, rows)] or {}
      end,
    },
  },
}
