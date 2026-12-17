-- Handiwork: keeps your tracking turned on.
-- Forever allows one tracking at a time. You pick one in the window; Handiwork turns it
-- back on after login, death, and anything else that clears it. Druids can pick a
-- different one for Cat Form (Track Humanoids), and Handiwork swaps as you shift.
-- If you turn on some other tracking yourself, Handiwork leaves it alone until it's cleared.

local _, HW = ...

local CAT_FORM = 1
local CHECK_EVERY = 2       -- seconds between quiet checks
local RETRY_AFTER = 4       -- seconds before trying again after an attempt
local BACKOFF_AFTER = 3     -- failed tries in a row before slowing down
local BACKOFF_WAIT = 30

local state = { lastTry = 0, fails = 0, lastWhy = nil, notMine = nil }

-- ---------- reading the game's tracking list (works with old and new return styles)

local function NumTypes()
  if C_Minimap and C_Minimap.GetNumTrackingTypes then return C_Minimap.GetNumTrackingTypes() or 0 end
  if GetNumTrackingTypes then return GetNumTrackingTypes() or 0 end
  return 0
end

local function Info(i)
  local a, b, c, d, e, g
  if C_Minimap and C_Minimap.GetTrackingInfo then
    a, b, c, d, e, g = C_Minimap.GetTrackingInfo(i)
  elseif GetTrackingInfo then
    a, b, c, d, e, g = GetTrackingInfo(i)
  end
  if type(a) == "table" then
    return { index = i, name = a.name, texture = a.texture, active = a.active and true or false,
             type = a.type, spellID = a.spellID }
  elseif a then
    return { index = i, name = a, texture = b, active = c and true or false, type = d, spellID = g }
  end
end

local function SetOn(i)
  if C_Minimap and C_Minimap.SetTracking then return C_Minimap.SetTracking(i, true) end
  if SetTracking then return SetTracking(i, true) end
  error("no SetTracking in this client")
end

local function Key(info) return info.spellID or info.name end

-- Every tracking you can pick (spell trackings: herbs, minerals, humanoids, treasure, fish...).
function HW:TrackingList()
  local list, any = {}, {}
  local ok, n = pcall(NumTypes)
  if not ok then self:Log("GetNumTrackingTypes failed: " .. tostring(n)); return list end
  for i = 1, n do
    local okI, info = pcall(Info, i)
    if okI and info then
      any[#any + 1] = info
      if info.type == "spell" or info.spellID then list[#list + 1] = info end
    elseif not okI then
      self:Log("GetTrackingInfo(" .. i .. ") failed: " .. tostring(info))
    end
  end
  if #list == 0 then list = any end   -- unknown layout: show everything rather than nothing
  return list
end

local function Find(list, key)
  if not key then return nil end
  for _, info in ipairs(list) do
    if Key(info) == key or info.name == key then return info end
  end
end

-- ---------- settings (saved per character)

local function Settings()
  HandiworkCharDB.tracking = HandiworkCharDB.tracking or { auto = true }
  return HandiworkCharDB.tracking
end
HW.TrackingSettings = Settings

function HW:IsDruid()
  local _, class = UnitClass("player")
  return class == "DRUID"
end

local function InCat()
  return HW:IsDruid() and GetShapeshiftFormID and GetShapeshiftFormID() == CAT_FORM
end

-- Gathering trackings Handiwork picks on its own from your professions,
-- in this order if you have more than one (you can change it in the window).
local GATHERING = {
  { spellID = 2383, name = "Find Herbs" },     -- Herbalism
  { spellID = 2580, name = "Find Minerals" },  -- Mining
  { spellID = nil,  name = "Find Fish" },      -- Fishing, if Forever has it
}

-- Nothing picked yet? Choose from this character's professions: whatever gathering
-- tracking the game gives it (the game only lists Find Herbs if you're an herbalist, etc.).
function HW:AutoPick()
  local s = Settings()
  local list = self:TrackingList()
  if s.main and s.autoPicked and #list > 0 and not Find(list, s.main) then
    s.main = nil   -- the profession it picked is gone (unlearned), so pick again
  end
  if s.main then return end
  for _, g in ipairs(GATHERING) do
    for _, info in ipairs(list) do
      if (g.spellID and info.spellID == g.spellID) or info.name == g.name then
        s.main = Key(info)
        s.autoPicked = true
        self:Log("Picked " .. info.name .. " from your professions.")
        return
      end
    end
  end
end

-- Which tracking we want right now (cat choice while in Cat Form, otherwise main).
function HW:WantedKey()
  self:AutoPick()
  local s = Settings()
  if InCat() and s.cat then return s.cat, "Cat Form" end
  return s.main, "main"
end

-- ---------- when it's safe to switch

local function OnGCD()
  local start, dur
  if C_Spell and C_Spell.GetSpellCooldown then
    local cd = C_Spell.GetSpellCooldown(61304)
    if type(cd) == "table" then start, dur = cd.startTime, cd.duration end
  elseif GetSpellCooldown then
    start, dur = GetSpellCooldown(61304)
  end
  return start and dur and dur > 0 and (start + dur - GetTime()) > 0
end

local function Blocked()
  if UnitIsDeadOrGhost("player") then return "dead" end
  if InCombatLockdown() or UnitAffectingCombat("player") then return "in combat" end
  if UnitOnTaxi and UnitOnTaxi("player") then return "on a flight" end
  if UnitCastingInfo and UnitCastingInfo("player") then return "casting" end
  if UnitChannelInfo and UnitChannelInfo("player") then return "channeling" end
  if IsStealthed and IsStealthed() then return "stealthed" end
  local okG, gcd = pcall(OnGCD)
  if okG and gcd then return "global cooldown" end
  return nil
end

local function Why(msg)  -- log a reason once, not every 2 seconds
  if state.lastWhy ~= msg then
    state.lastWhy = msg
    HW:Log(msg)
  end
end

-- ---------- the check

function HW:CheckTracking(reason, force)
  local s = Settings()
  if not s.auto and not force then return Why("Auto tracking is off.") end
  local key, which = self:WantedKey()
  if not key then return Why("No tracking picked yet for this character.") end

  local list = self:TrackingList()
  local want = Find(list, key)
  if not want then
    return Why("Picked tracking (" .. tostring(key) .. ") isn't on this character's list right now.")
  end
  if want.active then
    state.fails, state.notMine = 0, nil
    return Why(want.name .. " is on (" .. which .. ").")
  end

  -- Is some other tracking on? If it's one of ours (form swap), switch. If you picked it, leave it.
  for _, info in ipairs(list) do
    if info.active then
      local k = Key(info)
      local ours = (k == s.main or k == s.cat)
      if not ours and not force then
        state.notMine = info.name
        return Why("You turned on " .. info.name .. " yourself, so it's left alone until it's cleared.")
      end
    end
  end

  local blocked = Blocked()
  if blocked then return Why("Waiting to turn on " .. want.name .. ": " .. blocked .. ".") end

  local now = GetTime()
  local wait = (state.fails >= BACKOFF_AFTER) and BACKOFF_WAIT or RETRY_AFTER
  if now - state.lastTry < wait and not force then return end
  state.lastTry = now

  local ok, err = pcall(SetOn, want.index)
  state.lastWhy = nil
  if ok then
    self:Log(("Turning on %s (%s, because: %s)."):format(want.name, which, reason or "check"))
    C_Timer.After(1.5, function()
      local after = Find(self:TrackingList(), key)
      if after and after.active then
        state.fails = 0
        self:Log("  ...worked.")
      else
        state.fails = state.fails + 1
        self:Log(("  ...didn't take (try %d)."):format(state.fails))
      end
      if self.RefreshUI then self:RefreshUI() end
    end)
  else
    state.fails = state.fails + 1
    self:Log("SetTracking failed: " .. tostring(err))
  end
end

-- Picking from the window: main or cat. Turning it on right away counts as your own click.
function HW:PickTracking(slot, key)
  local s = Settings()
  s[slot] = key
  if slot == "main" then s.autoPicked = nil end   -- your own pick sticks
  state.fails, state.lastTry, state.lastWhy, state.notMine = 0, 0, nil, nil
  local picked = Find(self:TrackingList(), key)
  self:Log(("Picked %s for %s."):format(picked and picked.name or (key and tostring(key) or "nothing"),
    slot == "cat" and "Cat Form" or "main"))
  self:CheckTracking("picked in window", true)
end

function HW:TrackingReport()
  local s = Settings()
  local lines = { ("Tracking: auto=%s main=%s cat=%s inCat=%s blocked=%s fails=%d")
    :format(tostring(s.auto), tostring(s.main), tostring(s.cat), tostring(InCat()),
            tostring(Blocked()), state.fails) }
  for _, info in ipairs(self:TrackingList()) do
    lines[#lines + 1] = ("  [%d] %s  spell=%s type=%s %s"):format(info.index, tostring(info.name),
      tostring(info.spellID), tostring(info.type), info.active and "ON" or "")
  end
  return table.concat(lines, "\n")
end

-- ---------- events

local function Soon(reason, delay)
  C_Timer.After(delay or 1, function() HW:Safe("check", HW.CheckTracking, HW, reason) end)
end

HW:AfterLoad(function()
  Settings()
  local ticker = C_Timer.NewTicker(CHECK_EVERY, function()
    HW:Safe("check", HW.CheckTracking, HW, "regular check")
  end)
  HW.trackingTicker = ticker
end)

HW:On("PLAYER_ENTERING_WORLD", function() Soon("logged in", 3) end)
HW:On("PLAYER_UNGHOST", function() Soon("came back to life", 2) end)
HW:On("PLAYER_ALIVE", function() Soon("came back to life", 2) end)
HW:On("PLAYER_REGEN_ENABLED", function() Soon("left combat", 0.5) end)
HW:On("UPDATE_SHAPESHIFT_FORM", function() Soon("changed form", 0.3) end)
HW:On("MINIMAP_UPDATE_TRACKING", function()
  if HW.RefreshUI then HW:RefreshUI() end
end)
