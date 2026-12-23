-- Kaomoji picker: a block with moods on the left and faces on the right. Typing
-- narrows the moods, like fzf. Enter copies.
-- The faces and aliases come from bin/kaomoji. Open it with:
--   rex block new org.clabs.kaomoji.picker
-- or with the shortcut in init.lua, which sets close_after_copy to make it a popup.

local ACTIVE = rex.tui.style{ reverse = true }
local INACTIVE = rex.tui.style{ bold = true, underline = true }
local DIM = rex.tui.style{ dim = true }

local function kaomoji(view)
  -- A server that launchd started doesn't have ~/.local/bin on its own PATH.
  local result, err = rex.exec({ "kaomoji", view }, { env = { PATH = rex.exec.login_path() } })
  if not result then return nil, err end
  if not result.ok then return nil, result.stderr:match("[^\n]*") end
  return result.stdout
end

-- A list of { name, faces, aliases }, or nil and an error.
local function load_moods()
  local all, err = kaomoji("all")
  if not all then return nil, err end
  local synonyms, synonyms_err = kaomoji("synonyms")
  if not synonyms then return nil, synonyms_err end

  local moods, by_name = {}, {}
  -- "mood:" lines, each followed by its faces indented two spaces.
  for line in all:gmatch("[^\n]+") do
    local name = line:match("^(%S+):$")
    if name then
      by_name[name] = { name = name, faces = {}, aliases = {} }
      moods[#moods + 1] = by_name[name]
    else
      table.insert(moods[#moods].faces, line:sub(3))
    end
  end
  for alias, name in synonyms:gmatch("(%S+) (%S+)") do table.insert(by_name[name].aliases, alias) end
  return moods
end

-- How well query matches word: 1 is best, nil is no match.
local function rank(word, query)
  if word == query then return 1 end
  local at = word:find(query, 1, true)
  if at then return at == 1 and 2 or 3 end
  local from = 1
  for c in query:gmatch(".") do
    from = word:find(c, from, true)
    if not from then return nil end
    from = from + 1
  end
  return 4
end

local function filter(moods, query)
  query = query:lower():gsub("%s", "")
  if query == "" then return moods end
  local ranked = { {}, {}, {}, {} }
  for _, mood in ipairs(moods) do
    local best = rank(mood.name, query)
    for _, alias in ipairs(mood.aliases) do
      local r = rank(alias, query)
      if r and (not best or r < best) then best = r end
    end
    if best then table.insert(ranked[best], mood) end
  end
  local matches = {}
  for _, group in ipairs(ranked) do
    for _, mood in ipairs(group) do matches[#matches + 1] = mood end
  end
  return matches
end

-- The highlighted mood; without one, a mood with no name and no faces.
local function current(self) return self.matches[self.state.mood] or { faces = {} } end

-- Applies the query, if it changed, and starts again at the best match.
local function refilter(self)
  local s = self.state
  if self.field.text == s.query then return end
  s.query = self.field.text
  s.column, s.mood, s.face, s.copied = "moods", 1, 1, nil
  self.matches = filter(self.moods, s.query)
end

local function move(n)
  return function(self)
    local s = self.state
    local function step(i, count) return math.max(1, math.min(count, i + n)) end
    if s.column == "moods" then
      local mood = step(s.mood, #self.matches)
      if mood ~= s.mood then s.mood, s.face = mood, 1 end
    else
      s.face = step(s.face, #current(self).faces)
    end
    s.copied = nil
  end
end

local function go(column)
  return function(self) self.state.column = column end
end

rex.block_type{
  name = "org.clabs.kaomoji.picker",
  title = "Kaomoji",
  description = "Pick a kaomoji by mood and copy it",
  options = { close_after_copy = "boolean?" },

  create = function(self)
    local s = self.state
    s.column, s.mood, s.face, s.query = "moods", 1, 1, ""
    self.field = rex.tui.field{}
    self.moods, self.matches = {}, {} -- Rex draws while load_moods waits.
    local moods, err = load_moods()
    self.moods, s.error = moods or {}, err
    self.matches = self.moods
  end,

  draw = function(self, frame)
    local s = self.state
    if s.error then
      frame:print(1, 1, s.error)
      return
    end

    local prompt, below = frame:cut_top(1)
    local mark, input = prompt:cut_left(2)
    mark:print(1, 1, DIM(">"))
    input:field(self.field)

    local body, footer = below:cut_bottom(1)
    if s.copied then
      footer:print(1, 1, "copied " .. s.copied)
    else
      footer:hints{
        { key = "type", label = "filter" },
        { key = "↑↓", label = "move" },
        { key = "←→", label = "column" },
        { key = "enter", label = "copy" },
        { key = "esc", label = "clear" },
      }
    end

    -- Sized for every mood, so the columns stay put while the list narrows.
    local width = 0
    for _, mood in ipairs(self.moods) do width = math.max(width, rex.text.width(mood.name)) end
    local left, rest = body:cut_left(width)
    local gutter, right = rest:cut_left(3)
    for y = 1, gutter.height do gutter:print(2, y, DIM("│")) end

    local function column(area, name, items, selected)
      area:list{ items = items, selected = selected, selected_style = s.column == name and ACTIVE or INACTIVE }
    end
    local names = {}
    for i, mood in ipairs(self.matches) do names[i] = mood.name end
    column(left, "moods", names, s.mood)
    column(right, "faces", current(self).faces, s.face)
    if #names == 0 and s.query ~= "" then left:print(1, 1, DIM("no match")) end
  end,

  keys = {
    up = move(-1),
    down = move(1),
    ["ctrl+p"] = move(-1),
    ["ctrl+n"] = move(1),
    left = go("moods"),
    right = go("faces"),
    tab = function(self) self.state.column = self.state.column == "moods" and "faces" or "moods" end,
    enter = function(self)
      local face = current(self).faces[self.state.face]
      if not face then return end
      self.state.copied = face
      self:copy(face)
      -- Long enough to read "copied".
      if self.options.close_after_copy then self:after(0.4, function() self:close() end) end
    end,
    escape = function(self)
      if self.options.close_after_copy and self.field.text == "" then return self:close() end
      self.field.text = ""
      refilter(self)
    end,
  },

  -- Every key that `keys` doesn't bind.
  key = function(self, ev)
    if not self.field:key(ev) then return end
    refilter(self)
    self:redraw() -- The cursor can move without the text changing.
  end,

  on = {
    paste = function(self, ev)
      self.field:insert(ev.text)
      refilter(self)
    end,
  },

  methods = {
    selected = {
      description = "Return the highlighted mood and face, and the query",
      run = function(self)
        local s = self.state
        if s.error then return { error = s.error } end
        local mood = current(self)
        return { mood = mood.name, face = mood.faces[s.face], query = s.query }
      end,
    },
  },
}
