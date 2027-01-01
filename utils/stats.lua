local _, tfb = ...

tfb.stats = {}

local DAY = 86400

-- Bucket for the time a character had played before its first recorded
-- expansion. All other buckets are expansion levels (patch keys on Forever).
tfb.stats.BEFORE = "before"

-- "3d 4h", "2h 5m", "12m", "40s"
function tfb.stats:FormatShort(seconds)
  seconds = math.floor(seconds or 0)
  local days = math.floor(seconds / DAY)
  local hours = math.floor(seconds % DAY / 3600)
  local minutes = math.floor(seconds % 3600 / 60)

  if days > 0 then
    return days .. "d " .. hours .. "h"
  elseif hours > 0 then
    return hours .. "h " .. minutes .. "m"
  elseif minutes > 0 then
    return minutes .. "m"
  end
  return seconds .. "s"
end

function tfb.stats:GetClassName(classToken)
  if not classToken then
    return "Unknown class"
  end
  return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classToken] or classToken
end

-- "Name-Realm" -> "Name", "Realm". Forever's "Name Surname" has no realm part.
local function splitCharKey(charKey)
  local name, realm = charKey:match("^(.-)%-(.*)$")
  if not name then
    return charKey
  end
  return name, realm ~= "" and realm or nil
end

local function getBefore(charData)
  local before
  for _, data in pairs(charData.expansions) do
    before = math.min(before or data.createdAt, data.createdAt)
  end
  return before or 0
end

-- bucket: nil for the total
local function getSeconds(charData, bucket)
  if bucket == tfb.stats.BEFORE then
    return getBefore(charData)
  elseif bucket then
    local data = charData.expansions[bucket]
    return data and data.lastUpdate - data.createdAt or 0
  end
  local current = charData.expansions[charData.currentExpansionLevel]
  return current and current.lastUpdate or 0
end

local function sortBySeconds(list)
  table.sort(list, function(a, b)
    if a.seconds ~= b.seconds then
      return a.seconds > b.seconds
    end
    return a.name < b.name
  end)
  return list
end

-- Characters with playtime in the bucket, most played first.
-- filter.class limits the list to one class; false selects unknown classes.
function tfb.stats:GetCharacters(bucket, filter)
  local list = {}
  for charKey, charData in pairs(tfb.db:GetAllCharData()) do
    local seconds = getSeconds(charData, bucket)
    if seconds > 0 and (not filter or (charData.class or false) == filter.class) then
      local name, realm = splitCharKey(charKey)
      table.insert(list, {
        key = charKey,
        name = name,
        realm = realm,
        class = charData.class,
        level = charData.level,
        seconds = seconds,
      })
    end
  end
  return sortBySeconds(list)
end

-- Classes with playtime in the bucket, most played first. class is nil for
-- characters that have not logged in since classes are recorded.
function tfb.stats:GetClasses(bucket)
  local byClass, list = {}, {}
  for _, char in ipairs(tfb.stats:GetCharacters(bucket)) do
    local id = char.class or false
    local entry = byClass[id]
    if not entry then
      entry = { class = char.class, name = tfb.stats:GetClassName(char.class), seconds = 0, count = 0 }
      byClass[id] = entry
      table.insert(list, entry)
    end
    entry.seconds = entry.seconds + char.seconds
    entry.count = entry.count + 1
  end
  return sortBySeconds(list)
end

function tfb.stats:Sum(list)
  local total = 0
  for _, entry in ipairs(list) do
    total = total + entry.seconds
  end
  return total
end

-- Buckets that hold playtime, newest expansion or patch first, BEFORE last.
function tfb.stats:GetBuckets()
  local totals, before = {}, 0
  for _, charData in pairs(tfb.db:GetAllCharData()) do
    before = before + getBefore(charData)
    for level in pairs(charData.expansions) do
      totals[level] = (totals[level] or 0) + getSeconds(charData, level)
    end
  end

  local list = {}
  for level, seconds in pairs(totals) do
    if seconds > 0 then
      table.insert(list, { id = level, name = tfb.gameVersion:GetExpansionNameByLevel(level), seconds = seconds })
    end
  end
  table.sort(list, function(a, b) return a.id > b.id end)
  if before > 0 then
    table.insert(list, { id = tfb.stats.BEFORE, name = "Before tracking", seconds = before })
  end
  return list
end

-- Classes that do not start at level 1.
local FIRST_LEVEL = { DEATHKNIGHT = 8, DEMONHUNTER = 8, EVOKER = 10 }

-- One entry per level from the character's first one on. Where level-ups were not
-- recorded, only the time of the whole stretch is known: its levels share it
-- evenly and carry it as estimate = { from, to, seconds }. The level still being
-- played is marked inProgress; at max level it is left out, because that time is
-- not spent on reaching a level.
function tfb.stats:GetLevels(charKey)
  local charData = tfb.db:GetAllCharData()[charKey]
  local starts = charData and charData.levels
  if not starts then
    return {}
  end

  local known = {}
  for level in pairs(starts) do
    table.insert(known, level)
  end
  table.sort(known)
  if #known == 0 then
    return {}
  end

  local list = {}
  local function addStretch(from, to, seconds)
    local estimate = to > from and { from = from, to = to, seconds = seconds } or nil
    for level = from, to do
      table.insert(list, { level = level, seconds = seconds / (to - from + 1), estimate = estimate })
    end
  end

  local firstLevel = FIRST_LEVEL[charData.class] or 1
  if known[1] > firstLevel then
    addStretch(firstLevel, known[1] - 1, starts[known[1]])
  end
  for i = 1, #known - 1 do
    addStretch(known[i], known[i + 1] - 1, math.max(0, starts[known[i + 1]] - starts[known[i]]))
  end

  local last = known[#known]
  local maxLevel = tfb.character:GetMaxLevel()
  if not maxLevel or last < maxLevel then
    table.insert(list, {
      level = last,
      seconds = math.max(0, getSeconds(charData) - starts[last]),
      inProgress = true,
    })
  end
  return list
end

-- Noon keeps the day arithmetic clear of DST changes.
local function noon(year, month, day)
  return time({ year = year, month = month, day = day, hour = 12 })
end

-- Playtime of all characters per week (Monday to Sunday), oldest first, ending
-- with the current one. recorded is false for weeks before the first record.
function tfb.stats:GetWeeks(count)
  local today = date("*t")
  local monday = noon(today.year, today.month, today.day) - (today.wday + 5) % 7 * DAY

  local perWeek, oldest = {}, 0
  for _, charData in pairs(tfb.db:GetAllCharData()) do
    for day, seconds in pairs(charData.days or {}) do
      local y, m, d = day:match("^(%d+)-(%d+)-(%d+)$")
      if y then
        local daysAgo = math.floor((monday - noon(tonumber(y), tonumber(m), tonumber(d))) / DAY + 0.5)
        local week = math.max(0, math.ceil(daysAgo / 7))
        perWeek[week] = (perWeek[week] or 0) + seconds
        oldest = math.max(oldest, week)
      end
    end
  end

  local list = {}
  for week = count - 1, 0, -1 do
    table.insert(list, { start = monday - week * 7 * DAY, seconds = perWeek[week] or 0, recorded = week <= oldest })
  end
  return list
end
