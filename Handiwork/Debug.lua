-- Handiwork: shared bits and the built-in debug log.
-- The log is saved in WTF\Account\<account>\SavedVariables\Handiwork.lua,
-- and can be copied from the "Debug log" button in the window.

local ADDON, HW = ...
HW = HW or {}
_G.Handiwork = HW

do -- read from the .toc so the log and the errors list always agree
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local ok, v = false, nil
  if get then ok, v = pcall(get, ADDON or "Handiwork", "Version") end
  HW.VERSION = (ok and type(v) == "string" and v ~= "") and v or "?"
end
HW.LOG_MAX = 400

local f = CreateFrame("Frame")
HW.eventFrame = f
HW.handlers = {}

function HW:On(event, fn)
  if not self.handlers[event] then
    self.handlers[event] = {}
    pcall(f.RegisterEvent, f, event)  -- an event this client doesn't have is just skipped
  end
  table.insert(self.handlers[event], fn)
end

f:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(HW.handlers[event] or {}) do
    local ok, err = pcall(fn, event, ...)
    if not ok then HW:Log("ERROR in " .. event .. ": " .. tostring(err)) end
  end
end)

local pending = {}
function HW:Log(msg)
  if type(msg) == "string" and msg:find("^ERROR") then local R = _G.DevVulxErrors; if R and R.Caught then pcall(R.Caught, "Handiwork", msg) end end
  local line = date("%m-%d %H:%M:%S") .. "  " .. tostring(msg)
  do local R = _G.DevVulxErrors; if R and R.Note then pcall(R.Note, "Handiwork", line) end end
  if HandiworkDB and HandiworkDB.log then
    local log = HandiworkDB.log
    log[#log + 1] = line
    while #log > self.LOG_MAX do table.remove(log, 1) end
  else
    pending[#pending + 1] = line   -- before saved variables load
  end
  if self.OnLogChanged then pcall(self.OnLogChanged) end
end

function HW:Say(msg)
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffc8a165Handiwork:|r " .. msg)
  end
end

-- Runs fn safely; anything that breaks goes into the debug log instead of a red error box.
function HW:Safe(label, fn, ...)
  local res = { pcall(fn, ...) }
  if not res[1] then
    self:Log("ERROR in " .. label .. ": " .. tostring(res[2]))
    return nil
  end
  return unpack(res, 2)
end

HW:On("ADDON_LOADED", function(_, name)
  if name ~= ADDON then return end
  HandiworkDB = HandiworkDB or {}
  HandiworkDB.log = HandiworkDB.log or {}
  HandiworkCharDB = HandiworkCharDB or {}
  for _, line in ipairs(pending) do HandiworkDB.log[#HandiworkDB.log + 1] = line end
  wipe(pending)
  local build = GetBuildInfo and table.concat({ GetBuildInfo() }, " ") or "?"
  HW:Log(("--- Handiwork %s loaded (game %s)"):format(HW.VERSION, build))
  if HW.OnLoaded then for _, fn in ipairs(HW.OnLoaded) do HW:Safe("load", fn) end end
end)

HW.OnLoaded = {}
function HW:AfterLoad(fn) table.insert(self.OnLoaded, fn) end

-- Text for the "Debug log" window: settings and tracking list first, then the log.
function HW:Report()
  local out = {}
  local function add(s) out[#out + 1] = s end
  add("Handiwork " .. self.VERSION .. "  |  game " .. (GetBuildInfo and table.concat({ GetBuildInfo() }, " ") or "?"))
  local _, class = UnitClass("player")
  add("Character: " .. (UnitName("player") or "?") .. " (" .. tostring(class) .. ")")
  if self.TrackingReport then add(self:TrackingReport()) end
  if self.DataReport then add(self:DataReport()) end
  if self.MarketReport then add(self:MarketReport()) end
  if self.ExtrasReport then add(self:ExtrasReport()) end
  if self.GatherReport then add(self:GatherReport()) end
  if self.BarsReport then add(self:BarsReport()) end
  if HandiworkDB and HandiworkDB.recipes then
    local n, g = 0, 0
    for _, r in pairs(HandiworkDB.recipes) do n = n + 1; if r.gray then g = g + 1 end end
    local t = 0
    for _ in pairs(HandiworkDB.trainer or {}) do t = t + 1 end
    add(("Leveling data: %d of %d recipes have a gray level; %d trainer recipes remembered."):format(g, n, t))
  end
  add("")
  add("--- Log (newest last) ---")
  for _, line in ipairs((HandiworkDB and HandiworkDB.log) or {}) do add(line) end
  return table.concat(out, "\n")
end
