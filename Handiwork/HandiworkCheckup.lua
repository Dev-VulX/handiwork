-- Handiwork: its part of the add-on checkup (Checkup.lua runs it, together with Last Watch, Tendwell and Stashwise).
-- Every feature, tried one at a time. Nothing here crafts, buys, mails or casts anything.
local _, HW = ...
local CU = _G.DevVulxCheckup
if not CU then return end

local function Count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
local function ErrorsInLog() local n = 0 for _, l in ipairs(HandiworkDB and HandiworkDB.log or {}) do if l:find("ERROR", 1, true) then n = n + 1 end end return n end

local TABS = { "Tracking", "Characters", "Recipes", "Planner", "Leveling", "Smelting", "Gathering", "Professions", "Cooldowns" }
local function Steps()
  local S = {}
  local function Add(name, fn, opts) local st = { name = name, fn = fn }; for k, v in pairs(opts or {}) do st[k] = v end S[#S + 1] = st end
  Add("Saved data loaded", function()
    if not HandiworkDB then return false, "HandiworkDB isn't loaded" end
    return Count(HandiworkDB.chars) .. " characters, " .. Count(HandiworkDB.recipes) .. " recipes"
  end)
  Add("Read your professions", function() HW:ScanProfessions(); return "done" end)
  Add("Read your recipes", function()
    if not (_G.TradeSkillFrame and _G.TradeSkillFrame:IsShown() or _G.ProfessionsFrame and _G.ProfessionsFrame:IsShown()) then return "SKIP", "only while a profession window is open" end
    HW:ScanRecipes(); return Count(HandiworkDB.recipes) .. " recipes"
  end)
  Add("Cooldowns", function() HW:ScanSpellCooldowns() end)
  Add("Tracking", function() return HW:TrackingReport() end)
  Add("Prices and counts", function() return HW:MarketReport() end)
  Add("Crafting profit", function()
    if not HW:Worthwhile() then return "SKIP", "Worthwhile's market data isn't on" end
    local n, priced = 0, 0
    for _, e in ipairs(HW:AllRecipes() or {}) do n = n + 1; if e.item and HW:AHPrice(e.item) then priced = priced + 1 end end
    if n == 0 then return false, "Worthwhile is on but has no recipes" end
    return n .. " recipes, " .. priced .. " with an auction price"
  end)
  Add("Last Watch", function() 
    if not HW:HasLastWatch() then return "SKIP", "Last Watch isn't on" end
    return "connected: shows what's in the guild bank"
  end)
  Add("Shopping list", function() return #HW:ShoppingList() .. " things on it" end)
  Add("Smelting", function() return #HW:SmeltList() .. " bars" end)
  Add("Gathering", function() return HW:GatherReport() end)
  Add("Skinning colors", function()
    local have = HW:GatherSkill("skinning")
    if not have then return "SKIP", "this character doesn't have Skinning" end
    local lv = have < 100 and math.floor(have / 10) + 10 or math.floor(have / 5)
    local need = HW:SkinningFor(lv)
    return "level " .. lv .. " needs " .. need .. ": " .. tostring(HW:SkinTurns(need, have))
  end)
  Add("Bars", function() return HW:BarsReport() end)
  local tab
  Add("Window opens", function()
    tab = HandiworkDB.tab
    HW:OpenTab(1)
  end, { wait = 0.3 })
  for i, t in ipairs(TABS) do Add("Tab: " .. t, function() HW:OpenTab(i) end, { wait = 0.4 }) end
  Add("Window closes", function() HW:OpenTab(tab or 1); HW:Toggle() end)
  return S
end

CU.Register({
  id = "Handiwork", title = "Handiwork", order = 4, addon = "Handiwork",
  version = function() return HW.VERSION end,
  steps = Steps,
  store = function() if not HandiworkDB then return nil end HandiworkDB.checkup = HandiworkDB.checkup or {}; return HandiworkDB.checkup end,
  errorMark = ErrorsInLog,
  errorsSince = function(mark)
    local out, n = {}, 0
    for _, l in ipairs(HandiworkDB and HandiworkDB.log or {}) do if l:find("ERROR", 1, true) then n = n + 1; if n > mark then out[#out + 1] = l end end end
    return out
  end,
  report = function() return HW:Report() end,
  onUncaught = function(msg) HW:Log("ERROR uncaught: " .. tostring(msg)) end,
  onBlocked = function(text) HW:Log("ERROR blocked: " .. tostring(text)) end,
})
