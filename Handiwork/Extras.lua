-- Handiwork: the small extras.
--   Skill bar:   a small movable bar with this character's professions and the points gained
--                this session (and per hour). Click it to open Handiwork.
--   Alerts:      a chat line and a sound when a cooldown is ready on any character, and when
--                you've gathered everything for something in the queue.
--   Next rank:   tells you when you can train the next rank (Journeyman, Expert, Artisan).
--   Trainer:     remembers which recipes are waiting at the trainer, and adds a
--                "Learn all" button to profession trainers (learns what you can afford).

local _, HW = ...

local function Opt(key, default)
  HandiworkDB.opts = HandiworkDB.opts or {}
  local v = HandiworkDB.opts[key]
  if v == nil then return default end
  return v
end
function HW:Opt(key, default) return Opt(key, default) end
function HW:SetOpt(key, v)
  HandiworkDB.opts = HandiworkDB.opts or {}
  HandiworkDB.opts[key] = v
  self:Log(("Option %s = %s"):format(key, tostring(v)))
end

local function Chime() if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.READY_CHECK or 8960) end end

-- ---------- session skill gains

local session = { start = time(), first = {}, gainAt = nil }
HW.session = session

function HW:SessionGains()
  local me = self:Me()
  local out = {}
  for line, pf in pairs(me.profs or {}) do
    if session.first[line] == nil then session.first[line] = pf.skill or 0 end
    local gain = (pf.skill or 0) - session.first[line]
    local hours = math.max((time() - session.start) / 3600, 1 / 60)
    out[#out + 1] = { line = line, p = pf, gain = gain, perHour = gain / hours }
  end
  table.sort(out, function(a, b)
    local ka = a.p.kind == "primary" and 1 or 2
    local kb = b.p.kind == "primary" and 1 or 2
    if ka ~= kb then return ka < kb end
    return (a.p.name or "") < (b.p.name or "")
  end)
  return out
end

-- ---------- the skill bar

local bar
local function BuildBar()
  bar = CreateFrame("Button", "HandiworkSkillBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  bar:SetSize(220, 20)
  bar:SetFrameStrata("MEDIUM")
  bar:SetMovable(true); bar:EnableMouse(true); bar:SetClampedToScreen(true)
  bar:RegisterForDrag("LeftButton")
  bar:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  if bar.SetBackdrop then
    bar:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    bar:SetBackdropColor(0, 0, 0, 0.75)
    bar:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
  end
  local pos = HandiworkDB.barPos
  if pos then bar:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else bar:SetPoint("TOP", 0, -120) end
  bar:SetScript("OnDragStart", bar.StartMoving)
  bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    HandiworkDB.barPos = { p, rp, x, y }
  end)
  bar:SetScript("OnClick", function(_, button) if button == "RightButton" then HW:ToggleDebug() else HW:Toggle() end end)
  bar:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Handiwork: this session")
    for _, g in ipairs(HW:SessionGains()) do
      GameTooltip:AddDoubleLine(g.p.name or "?", ("%d/%d   +%d  (%.0f an hour)"):format(g.p.skill or 0, g.p.max or 0, g.gain, g.perHour),
        1, 0.82, 0, 1, 1, 1)
    end
    GameTooltip:AddLine("Click to open Handiwork. Drag to move.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
  bar.rows = {}
end

function HW:UpdateSkillBar()
  if not Opt("skillBar", true) then if bar then bar:Hide() end return end
  if not bar then BuildBar() end
  local gains = self:SessionGains()
  local shown = 0
  for i, g in ipairs(gains) do
    if g.p.kind == "primary" or g.gain > 0 then
      shown = shown + 1
      local row = bar.rows[shown]
      if not row then
        row = CreateFrame("StatusBar", nil, bar)
        row:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        row:SetStatusBarColor(0.75, 0.55, 0.2)
        row:SetSize(206, 12)
        local bg = row:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.5)
        row.icon = row:CreateTexture(nil, "OVERLAY"); row.icon:SetSize(12, 12); row.icon:SetPoint("LEFT", 1, 0)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.text:SetPoint("LEFT", row.icon, "RIGHT", 3, 0)
        row.gain = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.gain:SetPoint("RIGHT", -3, 0)
        row:EnableMouse(false)
        bar.rows[shown] = row
      end
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 7, -5 - (shown - 1) * 14)
      row:SetMinMaxValues(0, math.max(g.p.max or 1, 1))
      row:SetValue(g.p.skill or 0)
      row.icon:SetTexture(g.p.icon or 134400)
      row.text:SetText(("%s %d/%d"):format(g.p.name or "?", g.p.skill or 0, g.p.max or 0))
      row.gain:SetText(g.gain > 0 and ("|cff40ff40+%d|r"):format(g.gain) or "")
      row:Show()
    end
  end
  for i = shown + 1, #bar.rows do bar.rows[i]:Hide() end
  bar:SetHeight(math.max(20, 10 + shown * 14))
  bar:SetShown(shown > 0)
end

-- ---------- next rank

-- Rank you can train next: { name, max, needSkill, needLevel }
local RANKS = {
  { "Journeyman", 150, 50, 10 },
  { "Expert", 225, 125, 20 },
  { "Artisan", 300, 200, 35 },
}

function HW:NextRank(pf, level)
  if not pf or not pf.max then return nil end
  for _, r in ipairs(RANKS) do
    if pf.max < r[2] then
      local ready = (pf.skill or 0) >= r[3] and (level or 0) >= r[4]
      return { name = r[1], max = r[2], skill = r[3], level = r[4], ready = ready }
    end
  end
end

local function CheckRanks()
  local me = HW:Me()
  me.rankTold = me.rankTold or {}
  for line, pf in pairs(me.profs or {}) do
    local nr = HW:NextRank(pf, me.level)
    if nr and nr.ready and me.rankTold[line] ~= nr.name and Opt("alerts", true) then
      me.rankTold[line] = nr.name
      HW:Say(("You can train |cffffd100%s %s|r now (skill up to %d)."):format(nr.name, pf.name or "", nr.max))
      HW:Log("Rank reminder: " .. nr.name .. " " .. tostring(pf.name))
      Chime()
    end
  end
end

-- ---------- alerts

local function CheckCooldowns()
  if not Opt("alerts", true) then return end
  local now = time()
  for _, c in ipairs(HW:Characters()) do
    for _, cd in pairs(c.cooldowns or {}) do
      if cd.readyAt <= now and not cd.told and cd.readyAt > now - 3 * 86400 then
        cd.told = true
        local here = c.name == UnitName("player")
        HW:Say(("%s is ready%s."):format(cd.name or "A cooldown", here and "" or (" on " .. HW.ClassColored(c.name, c.class))))
        HW:Log("Cooldown ready: " .. tostring(cd.name) .. " on " .. tostring(c.name))
        Chime()
      end
    end
  end
end

-- "You now have everything to make X" for queued recipes this character knows.
local couldMake = {}
local function CheckCanMake()
  if not Opt("alerts", true) then return end
  local me = HW:Me()
  for _, e in ipairs(HandiworkDB.queue or {}) do
    local r = HandiworkDB.recipes[e.id]
    if r and me.recipes[r.line] and me.recipes[r.line][e.id] then
      local can = HW:CanMake(e.id) or 0
      local enough = can >= e.n
      if enough and couldMake[e.id] == false then
        HW:Say(("You have everything for %d %s."):format(e.n, r.name or "?"))
        HW:Log("Can make alert: " .. tostring(r.name))
        Chime()
      end
      couldMake[e.id] = enough
    end
  end
end

-- ---------- trainer

local function TrainerAPI()
  return GetNumTrainerServices and GetTrainerServiceInfo and BuyTrainerService and true or false
end

local learnBtn
-- Every recipe the trainer offers, learned or not, is remembered with the skill it needs and its cost,
-- so the leveling route knows what you can learn and when. Keyed by lower-case recipe name.
function HW:TrainerRecipe(name)
  return name and HandiworkDB.trainer and HandiworkDB.trainer[name:lower()]
end

local function TrainerServices()
  local list = {}
  local n = GetNumTrainerServices() or 0
  HandiworkDB.trainer = HandiworkDB.trainer or {}
  local saved = 0
  for i = 1, n do
    local name, _, kind = GetTrainerServiceInfo(i)
    local cost = GetTrainerServiceCost and GetTrainerServiceCost(i) or 0
    if name and kind ~= "header" then
      local skillName, rank
      if GetTrainerServiceSkillReq then skillName, rank = GetTrainerServiceSkillReq(i) end
      local level = GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(i) or nil
      HandiworkDB.trainer[name:lower()] = { skill = tonumber(rank) or 0, cost = cost or 0, level = level, prof = skillName }
      saved = saved + 1
    end
    if kind == "available" then
      list[#list + 1] = { i = i, name = name, cost = cost or 0 }
    end
  end
  HW:Log(("Trainer: remembered %d recipes with their skill and cost."):format(saved))
  return list
end

function HW:LearnAll()
  if not TrainerAPI() then return self:Log("Learn all: no trainer functions in this client.") end
  local list = TrainerServices()
  local money = GetMoney and GetMoney() or 0
  local todo = {}
  for _, s in ipairs(list) do
    if s.cost <= money then money = money - s.cost; todo[#todo + 1] = s end
  end
  if #todo == 0 then
    self:Say(#list == 0 and "Nothing left to learn here." or "Not enough money for any of these yet.")
    return
  end
  -- learn from the bottom up, one at a time, so the list doesn't shift under us
  table.sort(todo, function(a, b) return a.i > b.i end)
  self:Log(("Learn all: %d of %d."):format(#todo, #list))
  for k, s in ipairs(todo) do
    C_Timer.After((k - 1) * 0.4, function()
      local ok, err = pcall(BuyTrainerService, s.i)
      HW:Log(("  learn %s: %s"):format(tostring(s.name), ok and "ok" or tostring(err)))
    end)
  end
  self:Say(("Learning %d recipe%s."):format(#todo, #todo == 1 and "" or "s"))
end

local function OnTrainer()
  if not TrainerAPI() then return HW:Log("Trainer open, but no trainer functions in this client.") end
  if IsTradeskillTrainer and not IsTradeskillTrainer() then return end
  local list = TrainerServices()
  -- remember what's waiting, against the profession the trainer teaches
  local me = HW:Me()
  me.atTrainer = me.atTrainer or {}
  -- which profession this trainer teaches: the skill line of its first recipe, else the window title
  local profName
  local skillLine = GetTrainerServiceSkillLine and list[1] and GetTrainerServiceSkillLine(list[1].i)
  local frame = ClassTrainerFrame
  local t = frame and (frame.TitleText or _G.ClassTrainerNameText)
  local title = ((skillLine or "") .. " " .. ((t and t.GetText and t:GetText()) or "")):lower()
  for line, pf in pairs(me.profs or {}) do
    if pf.name and title:find(pf.name:lower(), 1, true) then profName = line end
  end
  if profName then me.atTrainer[profName] = { n = #list, at = time() } end
  HW:Log(("Trainer: %d to learn (%s)."):format(#list, profName and tostring(me.profs[profName].name) or "profession not matched"))

  local host = ClassTrainerFrame
  if host and not learnBtn then
    learnBtn = HW.ui.Button(host, "Learn all", 90)
    learnBtn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -30, -28)
    learnBtn:SetScript("OnClick", function() HW:LearnAll() end)
    learnBtn:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine("Learn all (Handiwork)")
      GameTooltip:AddLine("Learns every recipe here you can afford.", 1, 1, 1, true)
      GameTooltip:Show()
    end)
    learnBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  if learnBtn then
    learnBtn:SetShown(Opt("learnAll", true))
    learnBtn:SetEnabled(#list > 0)
  end
  if HW.RefreshUI then HW:RefreshUI() end
end

-- ---------- wiring

HW:AfterLoad(function()
  C_Timer.After(3, function() HW:Safe("skill bar", HW.UpdateSkillBar, HW) end)
  if C_Timer.NewTicker then
    C_Timer.NewTicker(30, function()
      HW:Safe("cooldown alerts", CheckCooldowns)
      HW:Safe("skill bar", HW.UpdateSkillBar, HW)
    end)
  end
end)

local bagTimer
HW:On("BAG_UPDATE_DELAYED", function()
  if bagTimer then return end
  bagTimer = true
  C_Timer.After(1, function() bagTimer = nil; HW:Safe("can make alerts", CheckCanMake); HW:RefreshUI() end)
end)
HW:On("SKILL_LINES_CHANGED", function() C_Timer.After(1, function() HW:Safe("skill bar", HW.UpdateSkillBar, HW); HW:Safe("ranks", CheckRanks) end) end)
HW:On("CHAT_MSG_SKILL", function() C_Timer.After(1, function() HW:Safe("skill bar", HW.UpdateSkillBar, HW); HW:Safe("ranks", CheckRanks) end) end)
HW:On("PLAYER_LEVEL_UP", function() C_Timer.After(2, function() HW:Safe("ranks", CheckRanks) end) end)
HW:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(6, function() HW:Safe("ranks", CheckRanks); HW:Safe("cooldown alerts", CheckCooldowns) end) end)
HW:On("TRAINER_SHOW", function() C_Timer.After(0.3, function() HW:Safe("trainer", OnTrainer) end) end)
HW:On("TRAINER_UPDATE", function() C_Timer.After(0.3, function() HW:Safe("trainer", OnTrainer) end) end)

function HW:ExtrasReport()
  return ("Options: skill bar %s, alerts %s, Learn all %s.  Trainer functions: %s.")
    :format(tostring(Opt("skillBar", true)), tostring(Opt("alerts", true)), tostring(Opt("learnAll", true)),
      TrainerAPI() and "yes" or "no")
end
