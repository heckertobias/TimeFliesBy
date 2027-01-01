local _, tfb = ...

tfb.StatsWindow = {}

local WIDTH, HEIGHT = 820, 560
local PADDING = 24
local INNER_WIDTH = WIDTH - 2 * PADDING
local HEADER_HEIGHT = 36
local TAB_HEIGHT = 34
local ROW_HEIGHT = 26
local WEEKS = 26

local GOLD = { 1.0, 0.82, 0.0 }
local MUTED = { 0.81, 0.78, 0.73 }
local EXPANSION_COLOR = { 0.78, 0.60, 0.18 }
local BEFORE_COLOR = { 0.45, 0.43, 0.49 }
local UNKNOWN_COLOR = { 0.55, 0.52, 0.58 }
local LEVEL_COLOR = { 0.71, 0.32, 0.70 }

local TABS = {
  { id = "overview", label = "Overview" },
  { id = "characters", label = "Characters" },
  { id = "classes", label = "Classes" },
  { id = "levels", label = "Levels" },
  { id = "history", label = "History" },
}

local window
local pages, tabButtons = {}, {}

-- What is shown. bucket nil = all time; classFilter nil = every class, false =
-- characters whose class is unknown; levelsChar nil = the current character.
local currentTab = "overview"
local bucket, classFilter, levelsChar

local showTab

-- ============================================
-- Building blocks
-- ============================================

local function createText(parent, font, color)
  local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  text:SetJustifyH("LEFT")
  text:SetWordWrap(false)
  if color then
    text:SetTextColor(color[1], color[2], color[3])
  end
  return text
end

local function createFill(parent, layer, color)
  local texture = parent:CreateTexture(nil, layer)
  texture:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
  return texture
end

local function classColor(class)
  if class then
    local r, g, b = tfb.colors:GetClassColor(class)
    if r then
      return { r, g, b }
    end
  end
  return UNKNOWN_COLOR
end

local function percent(part, whole)
  return whole > 0 and string.format("%.1f%%", part / whole * 100) or "0%"
end

local function plural(count, one, many)
  return count .. " " .. (count == 1 and one or many)
end

local function hideTooltip()
  GameTooltip:Hide()
end

-- item.tooltip is a list of lines; the first one is the title, the others are
-- { label, value } pairs or plain strings.
local function showTooltip(self)
  local lines = self.item and self.item.tooltip
  if not lines then
    return
  end
  GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
  GameTooltip:AddLine(lines[1], 1, 1, 1)
  for i = 2, #lines do
    if type(lines[i]) == "table" then
      GameTooltip:AddDoubleLine(lines[i][1], lines[i][2], 1, 0.82, 0, 1, 1, 1)
    else
      GameTooltip:AddLine(lines[i], 0.7, 0.7, 0.7, true)
    end
  end
  GameTooltip:Show()
end

-- List of horizontal bars. Rows are created on demand and reused.
-- layout: width, nameWidth, subWidth (0 = no second column), valueWidth
-- item: name, sub, seconds, color, tooltip, onClick
local function createBarList(parent, layout)
  local list = CreateFrame("Frame", nil, parent)
  list:SetSize(layout.width, 1)
  list.rows = {}

  local barLeft = 4 + layout.nameWidth + layout.subWidth
  local barWidth = layout.width - barLeft - layout.valueWidth - 12

  local function createRow(index)
    local row = CreateFrame("Button", nil, list)
    row:SetSize(layout.width, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)

    row.name = createText(row)
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(layout.nameWidth - 8)
    row.sub = createText(row, "GameFontHighlightSmall", MUTED)
    row.sub:SetPoint("LEFT", 4 + layout.nameWidth, 0)
    row.sub:SetWidth(math.max(1, layout.subWidth - 8))
    row.sub:SetShown(layout.subWidth > 0)
    row.bar = row:CreateTexture(nil, "ARTWORK")
    row.bar:SetPoint("LEFT", barLeft, 0)
    row.bar:SetHeight(14)
    row.value = createText(row)
    row.value:SetPoint("RIGHT", -4, 0)
    row.value:SetJustifyH("RIGHT")

    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", hideTooltip)
    row:SetScript("OnClick", function(self)
      if self.item.onClick then
        hideTooltip()
        self.item.onClick()
      end
    end)
    return row
  end

  function list:SetItems(items)
    local max = 1
    for _, item in ipairs(items) do
      max = math.max(max, item.seconds)
    end

    for i, item in ipairs(items) do
      local row = self.rows[i] or createRow(i)
      self.rows[i] = row
      row.item = item
      row.name:SetText(item.name)
      row.sub:SetText(item.sub or "")
      row.value:SetText(tfb.stats:FormatShort(item.seconds))
      row.bar:SetColorTexture(item.color[1], item.color[2], item.color[3])
      row.bar:SetWidth(math.max(2, item.seconds / max * barWidth))
      if item.onClick then
        row:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
        row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
      end
      row:Show()
    end
    for i = #items + 1, #self.rows do
      self.rows[i]:Hide()
    end
    self:SetHeight(math.max(1, #items * ROW_HEIGHT))
  end

  return list
end

local AXIS_WIDTH = 44
-- Seconds between two gridlines; the smallest one giving at most five lines wins.
local AXIS_STEPS = { 60, 300, 600, 1800, 3600, 7200, 10800, 21600, 43200, 86400 }

local function getAxisStep(max)
  for _, step in ipairs(AXIS_STEPS) do
    if max / step <= 5 then
      return step
    end
  end
  local step = AXIS_STEPS[#AXIS_STEPS]
  while max / step > 5 do
    step = step * 2
  end
  return step
end

local function formatAxis(seconds)
  if seconds == 0 then
    return "0"
  elseif seconds < 3600 then
    return seconds / 60 .. "m"
  elseif seconds % 86400 == 0 then
    return seconds / 86400 .. "d"
  end
  return seconds / 3600 .. "h"
end

-- Column chart.
-- item: seconds (nil = no column), label (x axis, optional), color, alpha,
-- tooltip
-- axisMax: optional top of the axis; higher columns are cut off there
local function createColumnChart(parent, width, height)
  local chart = CreateFrame("Frame", nil, parent)
  chart:SetSize(width, height)
  chart.columns, chart.lines = {}, {}

  local plotWidth = width - AXIS_WIDTH

  local function createColumn()
    local column = CreateFrame("Frame", nil, chart)
    column:SetHeight(height)
    column:EnableMouse(true)
    column.hover = createFill(column, "BACKGROUND", { 1, 1, 1, 0.08 })
    column.hover:SetAllPoints()
    column.hover:Hide()
    column.bar = column:CreateTexture(nil, "ARTWORK")
    column.bar:SetPoint("BOTTOM")
    column.label = createText(column, "GameFontHighlightSmall", MUTED)
    column.label:SetPoint("TOP", column, "BOTTOM", 0, -6)
    column:SetScript("OnEnter", function(self)
      self.hover:Show()
      showTooltip(self)
    end)
    column:SetScript("OnLeave", function(self)
      self.hover:Hide()
      hideTooltip()
    end)
    return column
  end

  local function createLine()
    local line = createFill(chart, "BACKGROUND", { 1, 1, 1, 0.12 })
    line:SetSize(plotWidth, 1)
    line.label = createText(chart, "GameFontHighlightSmall", MUTED)
    line.label:SetPoint("RIGHT", line, "LEFT", -8, 0)
    return line
  end

  function chart:SetItems(items, axisMax)
    local max = 60
    for _, item in ipairs(items) do
      max = math.max(max, item.seconds or 0)
    end
    max = math.min(max, math.max(60, axisMax or max))
    local step = getAxisStep(max)
    local lineCount = math.ceil(max / step) + 1
    local top = (lineCount - 1) * step

    for i = 1, lineCount do
      local line = self.lines[i] or createLine()
      self.lines[i] = line
      line:SetPoint("BOTTOMLEFT", AXIS_WIDTH, (i - 1) / (lineCount - 1) * height)
      line.label:SetText(formatAxis((i - 1) * step))
      line:Show()
      line.label:Show()
    end
    for i = lineCount + 1, #self.lines do
      self.lines[i]:Hide()
      self.lines[i].label:Hide()
    end

    local slot = plotWidth / math.max(1, #items)
    for i, item in ipairs(items) do
      local column = self.columns[i] or createColumn()
      self.columns[i] = column
      column.item = item
      column:SetWidth(slot)
      column:SetPoint("BOTTOMLEFT", AXIS_WIDTH + (i - 1) * slot, 0)
      column.bar:SetWidth(math.min(24, slot * 0.72))
      column.bar:SetShown(item.seconds ~= nil)
      if item.seconds then
        column.bar:SetHeight(math.max(1, math.min(1, item.seconds / top) * height))
        column.bar:SetColorTexture(item.color[1], item.color[2], item.color[3], item.alpha or 1)
      end
      column.label:SetText(item.label or "")
      column:Show()
    end
    for i = #items + 1, #self.columns do
      self.columns[i]:Hide()
    end
  end

  return chart
end

-- Row of up to five label/value pairs, spread evenly.
local function createFigures(parent)
  local figures = CreateFrame("Frame", nil, parent)
  figures:SetSize(INNER_WIDTH, 42)
  for i = 1, 5 do
    local label = createText(figures, "GameFontHighlightSmall", MUTED)
    local value = createText(figures, "GameFontHighlightLarge")
    value:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -5)
    figures[i] = { label = label, value = value }
  end

  function figures:SetValues(values)
    for i = 1, 5 do
      self[i].label:SetPoint("TOPLEFT", (i - 1) * INNER_WIDTH / math.max(4, #values), 0)
      self[i].label:SetText(values[i] and values[i][1] or "")
      self[i].value:SetText(values[i] and values[i][2] or "")
    end
  end

  return figures
end

local function createDropdown(parent, width, setup)
  local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  dropdown:SetWidth(width)
  dropdown:SetupMenu(setup)
  return dropdown
end

-- ============================================
-- List items
-- ============================================

local function openLevels(charKey)
  levelsChar = charKey
  showTab("levels")
end

local function characterItems(characters)
  local total, items = tfb.stats:Sum(characters), {}
  for _, char in ipairs(characters) do
    local className = tfb.stats:GetClassName(char.class)
    local tooltip = { char.name }
    if char.realm then
      table.insert(tooltip, char.realm)
    end
    table.insert(tooltip, { "Time played", tfb.chat:FormatPlaytime(char.seconds) })
    table.insert(tooltip, { "Share", percent(char.seconds, total) })
    if not char.class then
      table.insert(tooltip, "Class and level are known after this character's next login.")
    end
    table.insert(items, {
      name = char.name,
      sub = char.level and className .. ", " .. char.level or className,
      seconds = char.seconds,
      color = classColor(char.class),
      tooltip = tooltip,
      onClick = function() openLevels(char.key) end,
    })
  end
  return items
end

local function classItems(classes)
  local total, items = tfb.stats:Sum(classes), {}
  for _, entry in ipairs(classes) do
    table.insert(items, {
      name = entry.name,
      sub = plural(entry.count, "character", "characters"),
      seconds = entry.seconds,
      color = classColor(entry.class),
      tooltip = {
        entry.name,
        { "Time played", tfb.chat:FormatPlaytime(entry.seconds) },
        { "Share", percent(entry.seconds, total) },
      },
      onClick = function()
        classFilter = entry.class or false
        showTab("characters")
      end,
    })
  end
  return items
end

local function firstItems(items, count)
  local list = {}
  for i = 1, math.min(count, #items) do
    list[i] = items[i]
  end
  return list
end

-- ============================================
-- Pages: each has a Refresh method
-- ============================================

local function createHeading(parent, text)
  local heading = createText(parent, "GameFontNormalMed3")
  heading:SetText(text)
  return heading
end

local function createOverview(page)
  local columnWidth = (INNER_WIDTH - 40) / 2
  local layout = { width = columnWidth, nameWidth = 130, subWidth = 0, valueWidth = 74 }

  local label = createText(page, nil, MUTED)
  label:SetPoint("TOPLEFT", 0, 0)
  label:SetText("Total time played")
  local total = createText(page)
  total:SetFont(STANDARD_TEXT_FONT, 44, "")
  total:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -6)
  local count = createText(page, nil, MUTED)
  count:SetPoint("TOPLEFT", total, "BOTTOMLEFT", 0, -6)

  local bucketHeading = createHeading(page, tfb.gameVersion:IsForever() and "By patch" or "By expansion")
  bucketHeading:SetPoint("TOPLEFT", 0, -128)
  local bucketList = createBarList(page, { width = columnWidth, nameWidth = 150, subWidth = 0, valueWidth = 74 })
  bucketList:SetPoint("TOPLEFT", bucketHeading, "BOTTOMLEFT", -4, -8)

  local charHeading = createHeading(page, "Most played characters")
  charHeading:SetPoint("TOPLEFT", columnWidth + 40, 0)
  local charList = createBarList(page, layout)
  charList:SetPoint("TOPLEFT", charHeading, "BOTTOMLEFT", -4, -8)

  local classHeading = createHeading(page, "Most played classes")
  classHeading:SetPoint("TOPLEFT", columnWidth + 40, -196)
  local classList = createBarList(page, layout)
  classList:SetPoint("TOPLEFT", classHeading, "BOTTOMLEFT", -4, -8)

  function page:Refresh()
    local characters = tfb.stats:GetCharacters()
    local totalSeconds = tfb.stats:Sum(characters)
    total:SetText(tfb.stats:FormatShort(totalSeconds))
    count:SetText("on " .. plural(#characters, "character", "characters"))

    local buckets = {}
    for _, entry in ipairs(tfb.stats:GetBuckets()) do
      local isBefore = entry.id == tfb.stats.BEFORE
      table.insert(buckets, {
        name = entry.name,
        seconds = entry.seconds,
        color = isBefore and BEFORE_COLOR or EXPANSION_COLOR,
        tooltip = {
          entry.name,
          { "Time played", tfb.chat:FormatPlaytime(entry.seconds) },
          isBefore and "Played before the addon knew the character." or nil,
        },
        onClick = function()
          bucket = entry.id
          showTab("characters")
        end,
      })
    end
    bucketList:SetItems(firstItems(buckets, 10))
    charList:SetItems(firstItems(characterItems(characters), 5))
    classList:SetItems(firstItems(classItems(tfb.stats:GetClasses()), 5))
  end
end

-- Shared by the characters and the classes page.
local function createListPage(page, getItems, getSummary)
  local update

  local dropdown = createDropdown(page, 200, function(_, root)
    local function add(name, id)
      root:CreateRadio(name, function() return bucket == id end, function()
        bucket = id
        update()
      end)
    end
    add("All time", nil)
    for _, entry in ipairs(tfb.stats:GetBuckets()) do
      add(entry.name, entry.id)
    end
  end)
  dropdown:SetPoint("TOPLEFT")

  local summary = createText(page, nil, MUTED)
  summary:SetPoint("TOPRIGHT", 0, -6)

  local scrollFrame = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
  scrollFrame:SetPoint("TOPLEFT", 0, -40)
  scrollFrame:SetPoint("BOTTOMRIGHT", -24, 0)
  local list = createBarList(scrollFrame, { width = INNER_WIDTH - 24, nameWidth = 150, subWidth = 150, valueWidth = 74 })
  scrollFrame:SetScrollChild(list)

  update = function()
    local entries = getItems()
    list:SetItems(entries)
    summary:SetText(getSummary(entries))
    scrollFrame:SetVerticalScroll(0)
  end

  function page:Refresh()
    update()
    -- Buckets or the selection may have changed outside of the dropdown.
    dropdown:GenerateMenu()
  end
end

local function createCharacters(page)
  createListPage(page, function()
    return characterItems(tfb.stats:GetCharacters(bucket, classFilter ~= nil and { class = classFilter } or nil))
  end, function(items)
    local text = plural(#items, "character", "characters") .. ", " .. tfb.stats:FormatShort(tfb.stats:Sum(items))
    if classFilter ~= nil then
      text = tfb.stats:GetClassName(classFilter or nil) .. ": " .. text
    end
    return text
  end)
end

local function createClasses(page)
  createListPage(page, function()
    return classItems(tfb.stats:GetClasses(bucket))
  end, function(items)
    return tfb.stats:FormatShort(tfb.stats:Sum(items))
  end)
end

local CHART_HEIGHT = 270

local function createLevels(page)
  local update

  local dropdown = createDropdown(page, 260, function(_, root)
    root:SetScrollMode(400)
    for _, char in ipairs(tfb.stats:GetCharacters()) do
      if #tfb.stats:GetLevels(char.key) > 0 or char.key == levelsChar then
        root:CreateRadio(char.realm and char.name .. " - " .. char.realm or char.name, function()
          return levelsChar == char.key
        end, function()
          levelsChar = char.key
          update()
        end)
      end
    end
  end)
  dropdown:SetPoint("TOPLEFT")

  local figures = createFigures(page)
  figures:SetPoint("TOPLEFT", 0, -46)
  local chart = createColumnChart(page, INNER_WIDTH, CHART_HEIGHT)
  chart:SetPoint("TOPLEFT", 0, -108)

  local estimateHint = createText(page, "GameFontHighlightSmall", MUTED)
  estimateHint:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", AXIS_WIDTH, -32)
  estimateHint:SetText("Grey: not recorded individually. The time these levels took together is spread evenly.")

  local empty = createText(page, "GameFontHighlightLarge")
  empty:SetPoint("CENTER", 0, 10)
  empty:SetText("No levels recorded yet")
  local emptyHint = createText(page, nil, MUTED)
  emptyHint:SetPoint("TOP", empty, "BOTTOM", 0, -8)
  emptyHint:SetText("Recording starts with this character's next login or level-up.")

  update = function()
    local levels = levelsChar and tfb.stats:GetLevels(levelsChar) or {}
    local hasLevels = #levels > 0
    figures:SetShown(hasLevels)
    chart:SetShown(hasLevels)
    empty:SetShown(not hasLevels)
    emptyHint:SetShown(not hasLevels)
    estimateHint:Hide()
    if not hasLevels then
      return
    end

    local items, sum, count = {}, 0, 0
    local fastest, slowest, current
    local estimatedSeconds, estimatedCount = 0, 0
    for _, entry in ipairs(levels) do
      local name = "Level " .. entry.level
      local tooltip = { name }
      if entry.inProgress then
        current = entry
        table.insert(tooltip, { "So far", tfb.chat:FormatPlaytime(entry.seconds) })
      elseif entry.estimate then
        local estimate = entry.estimate
        estimatedSeconds, estimatedCount = estimatedSeconds + entry.seconds, estimatedCount + 1
        table.insert(tooltip, {
          "Levels " .. estimate.from .. "-" .. estimate.to .. " together",
          tfb.chat:FormatPlaytime(estimate.seconds),
        })
        table.insert(tooltip, { "Average per level", tfb.chat:FormatPlaytime(math.floor(entry.seconds)) })
        table.insert(tooltip, "Not recorded individually.")
      else
        sum, count = sum + entry.seconds, count + 1
        if not fastest or entry.seconds < fastest.seconds then fastest = entry end
        if not slowest or entry.seconds > slowest.seconds then slowest = entry end
        table.insert(tooltip, { "Time", tfb.chat:FormatPlaytime(entry.seconds) })
      end
      table.insert(items, {
        seconds = entry.seconds,
        label = (#levels <= 20 or entry.level % 5 == 0) and tostring(entry.level) or nil,
        color = entry.estimate and BEFORE_COLOR or LEVEL_COLOR,
        alpha = entry.inProgress and 0.5 or 1,
        tooltip = tooltip,
      })
    end
    -- Time at a former level cap can make the estimate huge. It must not flatten
    -- the recorded levels; the tooltip still has the full value.
    chart:SetItems(items, slowest and 3 * math.max(slowest.seconds, current and current.seconds or 0) or nil)
    estimateHint:SetShown(estimatedCount > 0)

    local values = {}
    if current then
      table.insert(values, { "Level " .. current.level .. " so far", tfb.stats:FormatShort(current.seconds) })
    end
    if count > 0 then
      table.insert(values, { "Average level", tfb.stats:FormatShort(sum / count) })
      table.insert(values, { "Fastest level", fastest.level .. " (" .. tfb.stats:FormatShort(fastest.seconds) .. ")" })
      table.insert(values, { "Slowest level", slowest.level .. " (" .. tfb.stats:FormatShort(slowest.seconds) .. ")" })
    end
    if estimatedCount > 0 then
      table.insert(values, { plural(estimatedCount, "level", "levels") .. " not recorded", tfb.stats:FormatShort(estimatedSeconds) })
    end
    figures:SetValues(values)
  end

  function page:Refresh()
    levelsChar = levelsChar or tfb.character:GetCharKey()
    update()
    dropdown:GenerateMenu()
  end
end

local function createHistory(page)
  local heading = createHeading(page, "Time played per week, all characters")
  heading:SetPoint("TOPLEFT", 0, -6)
  local figures = createFigures(page)
  figures:SetPoint("TOPLEFT", 0, -46)
  local chart = createColumnChart(page, INNER_WIDTH, CHART_HEIGHT)
  chart:SetPoint("TOPLEFT", 0, -108)

  function page:Refresh()
    local weeks = tfb.stats:GetWeeks(WEEKS)
    local items, sum, count, busiest = {}, 0, 0, 0
    local lastMonth
    for i, week in ipairs(weeks) do
      local month = date("%b", week.start)
      local seconds
      if week.recorded then
        seconds = week.seconds
        sum, count = sum + seconds, count + 1
        busiest = math.max(busiest, seconds)
      end
      table.insert(items, {
        seconds = seconds,
        -- The first column may start mid-month, so only month changes are labeled.
        label = i > 1 and month ~= lastMonth and month or nil,
        color = EXPANSION_COLOR,
        tooltip = {
          "Week of " .. date("%d %b %Y", week.start),
          seconds and { "Time played", tfb.chat:FormatPlaytime(seconds) } or "Not recorded",
        },
      })
      lastMonth = month
    end
    chart:SetItems(items)
    figures:SetValues({
      { "This week", tfb.stats:FormatShort(weeks[#weeks].seconds) },
      { "Average week", tfb.stats:FormatShort(sum / math.max(1, count)) },
      { "Busiest week", tfb.stats:FormatShort(busiest) },
      { "Last " .. WEEKS .. " weeks", tfb.stats:FormatShort(sum) },
    })
  end
end

local PAGE_BUILDERS = {
  overview = createOverview,
  characters = createCharacters,
  classes = createClasses,
  levels = createLevels,
  history = createHistory,
}

-- ============================================
-- Window
-- ============================================

showTab = function(id)
  tfb.SaveSession()
  currentTab = id
  for _, tab in ipairs(TABS) do
    local active = tab.id == id
    local color = active and { 1, 1, 1 } or MUTED
    tabButtons[tab.id].text:SetTextColor(color[1], color[2], color[3])
    tabButtons[tab.id].line:SetShown(active)
    if pages[tab.id] then
      pages[tab.id]:SetShown(active)
    end
  end

  local page = pages[id]
  if not page then
    page = CreateFrame("Frame", nil, window)
    page:SetPoint("TOPLEFT", PADDING, -(HEADER_HEIGHT + TAB_HEIGHT + 20))
    page:SetPoint("BOTTOMRIGHT", -PADDING, 20)
    pages[id] = page
    PAGE_BUILDERS[id](page)
  end
  page:Refresh()
end

local function createTabs()
  local strip = createFill(window, "BORDER", { 0.13, 0.12, 0.15 })
  strip:SetPoint("TOPLEFT", 1, -HEADER_HEIGHT)
  strip:SetPoint("TOPRIGHT", -1, -HEADER_HEIGHT)
  strip:SetHeight(TAB_HEIGHT)

  local x = PADDING - 14
  for _, tab in ipairs(TABS) do
    local button = CreateFrame("Button", nil, window)
    button.text = createText(button)
    button.text:SetPoint("CENTER")
    button.text:SetText(tab.label)
    button:SetSize(button.text:GetStringWidth() + 28, TAB_HEIGHT)
    button:SetPoint("TOPLEFT", x, -HEADER_HEIGHT)
    button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
    button.line = createFill(button, "ARTWORK", GOLD)
    button.line:SetPoint("BOTTOMLEFT")
    button.line:SetPoint("BOTTOMRIGHT")
    button.line:SetHeight(2)
    button:SetScript("OnClick", function()
      classFilter = nil
      showTab(tab.id)
    end)
    tabButtons[tab.id] = button
    x = x + button:GetWidth()
  end
end

-- Flat, because Blizzard's red close button does not match the window.
local function createCloseButton(parent)
  local close = CreateFrame("Button", nil, parent)
  close:SetSize(HEADER_HEIGHT - 1, HEADER_HEIGHT - 1)
  close:SetPoint("RIGHT")
  close:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
  close:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)

  local lines = {}
  for i, direction in ipairs({ 1, -1 }) do
    local line = close:CreateLine(nil, "ARTWORK")
    line:SetThickness(2)
    line:SetStartPoint("CENTER", close, -5, 5 * direction)
    line:SetEndPoint("CENTER", close, 5, -5 * direction)
    lines[i] = line
  end

  local function setColor(color)
    for _, line in ipairs(lines) do
      line:SetColorTexture(color[1], color[2], color[3])
    end
  end
  setColor(MUTED)

  close:SetScript("OnEnter", function() setColor({ 1, 1, 1 }) end)
  close:SetScript("OnLeave", function() setColor(MUTED) end)
  close:SetScript("OnClick", function() window:Hide() end)
end

local function createWindow()
  window = CreateFrame("Frame", "TFBStatsWindow", UIParent)
  window:Hide()
  window:SetSize(WIDTH, HEIGHT)
  window:SetPoint("CENTER")
  window:SetFrameStrata("HIGH")
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  window:EnableMouse(true)
  window:SetMovable(true)
  -- Closes the window with Escape.
  table.insert(UISpecialFrames, "TFBStatsWindow")

  local border = createFill(window, "BACKGROUND", { 0.36, 0.33, 0.25 })
  border:SetAllPoints()
  local background = createFill(window, "BORDER", { 0.105, 0.10, 0.12 })
  background:SetDrawLayer("BORDER", -2)
  background:SetPoint("TOPLEFT", 1, -1)
  background:SetPoint("BOTTOMRIGHT", -1, 1)

  local header = CreateFrame("Frame", nil, window)
  header:SetPoint("TOPLEFT", 1, -1)
  header:SetPoint("TOPRIGHT", -1, -1)
  header:SetHeight(HEADER_HEIGHT - 1)
  createFill(header, "BACKGROUND", { 0.16, 0.14, 0.18 }):SetAllPoints()
  header:EnableMouse(true)
  header:RegisterForDrag("LeftButton")
  header:SetScript("OnDragStart", function() window:StartMoving() end)
  header:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)

  local title = createText(header, "GameFontNormalLarge")
  title:SetPoint("LEFT", PADDING - 1, 0)
  title:SetText("Time Flies By")

  createCloseButton(header)

  createTabs()

  window:SetScript("OnShow", function()
    showTab(currentTab)
  end)
end

function tfb.StatsWindow:Toggle()
  if not window then
    createWindow()
  end
  window:SetShown(not window:IsShown())
end
