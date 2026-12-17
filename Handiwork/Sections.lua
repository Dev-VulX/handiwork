-- Handiwork: the Professions tab, one section per profession.
--   Enchanting: everything in your bags that can be disenchanted, what it turns into, what that's
--               worth against selling it, and a Disenchant button.
--   Alchemy:    transmute timers on every character, and the Philosopher's Stone (recipe, reagents,
--               who has it). Profit list in one click.
--   Engineering: your gadgets, bombs and bots, and the gadget bar.
--   Fishing:    skill, lure, pole, your fishing gear, and the fishing bar.
--   Cooking:    what you can cook right now, buff foods first.
--   First Aid:  bandages you can make, and the cloth on all your characters.

local _, HW = ...

local SECTIONS = { "Enchanting", "Alchemy", "Engineering", "Fishing", "Cooking", "First Aid" }
local ICONS = {
  Enchanting = "Interface\\Icons\\Trade_Engraving", Alchemy = "Interface\\Icons\\Trade_Alchemy",
  Engineering = "Interface\\Icons\\Trade_Engineering", Fishing = "Interface\\Icons\\Trade_Fishing",
  Cooking = "Interface\\Icons\\INV_Misc_Food_15", ["First Aid"] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
}
local CLOTH = { 2589, 2592, 4306, 4338, 14047 }      -- linen, wool, silk, mageweave, runecloth
local STONE = 9149                                    -- Philosopher's Stone
local STONE_MATS = { { 3575, 4 }, { 9262, 1 }, { 8831, 4 }, { 4625, 4 } }

local X = { sec = "Enchanting", panes = {}, btns = {} }

local function ProfFor(c, word)
  for line, pf in pairs(c and c.profs or {}) do
    if (pf.name or ""):lower():find(word:lower(), 1, true) then return line, pf end
  end
end

-- ---------- generic "what you can make" list (cooking, first aid)

local function MakeList(p, U)
  local L = U.List(p, 30, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", 2, 0)
    r.name = U.Text(r); r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 0); r.name:SetPoint("RIGHT", -150, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.line2 = U.Text(r, "GameFontHighlightSmall", 0.75, 0.75, 0.75)
    r.line2:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1); r.line2:SetPoint("RIGHT", -150, 0)
    r.line2:SetJustifyH("LEFT"); r.line2:SetWordWrap(false)
    r.make = U.Text(r, "GameFontHighlightSmall"); r.make:SetPoint("RIGHT", -76, 0)
    r.q = U.Button(r, "Queue", 66); r.q:SetPoint("RIGHT", -4, 0)
    r.q:SetScript("OnClick", function(self)
      local d = self:GetParent().data
      HW:QueueAdd(d.id, math.max(1, d.can or 0))
    end)
    r:SetScript("OnEnter", function(self) HW:RecipeTooltip(self, self.data) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    r.icon:SetTexture(d.r.icon or 134400)
    local col = HW.ui.DIFF[d.diff] or HW.ui.DIFF[3]
    r.name:SetText(d.r.name or "?")
    r.name:SetTextColor(col[1], col[2], col[3])
    local parts = {}
    for _, rg in ipairs(d.r.reagents or {}) do parts[#parts + 1] = rg[2] .. " " .. HW:ItemName(rg[1]) end
    r.line2:SetText((d.buff and "|cff40ff40buff food|r  " or "") .. table.concat(parts, ", "))
    r.make:SetText(d.can > 0 and ("|cff40ff40make %d|r"):format(d.can) or ("|cff888888make 0|r" .. (d.alts > 0 and ("  |cffaaaaaa(%d with alts)|r"):format(d.alts) or "")))
  end)
  return L
end

local buffCache = {}
local function IsBuffFood(itemID)
  if not itemID then return false end
  if buffCache[itemID] ~= nil then return buffCache[itemID] end
  local res = false
  if C_TooltipInfo and C_TooltipInfo.GetItemByID then
    local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
    if ok and data and data.lines then
      for _, l in ipairs(data.lines) do
        local t = (l.leftText or ""):lower()
        if t:find("well fed", 1, true) or t:find("spend at least 10 seconds eating", 1, true) then res = true break end
      end
      buffCache[itemID] = res
    end
  end
  return res
end

local function CanMakeRows(word, buffFirst)
  local me = HW:Me()
  local line = ProfFor(me, word)
  if not line then return nil end
  local rows = {}
  for id, diff in pairs(me.recipes[line] or {}) do
    local r = HandiworkDB.recipes[id]
    if r and r.reagents and #r.reagents > 0 then
      local can = HW:CanMake(id) or 0
      local alts = math.huge
      for _, rg in ipairs(r.reagents) do alts = math.min(alts, math.floor(HW:Have(rg[1]) / rg[2])) end
      if alts == math.huge then alts = 0 end
      rows[#rows + 1] = { id = id, r = r, diff = diff, can = can, alts = alts, buff = buffFirst and IsBuffFood(r.out) or false }
    end
  end
  table.sort(rows, function(a, b)
    if (a.can > 0) ~= (b.can > 0) then return a.can > 0 end
    if a.buff ~= b.buff then return a.buff end
    if a.diff ~= b.diff then return a.diff < b.diff end
    return (a.r.name or "") < (b.r.name or "")
  end)
  return rows
end

-- ---------- building the tab

function HW.BuildSections(p)
  local U = HW.ui
  -- the profession buttons down the left
  for i, name in ipairs(SECTIONS) do
    local b = CreateFrame("Button", nil, p)
    b:SetSize(130, 34)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * 38)
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(1, 1, 1, 0.04)
    b.sel = b:CreateTexture(nil, "BORDER"); b.sel:SetAllPoints(); b.sel:SetColorTexture(1, 0.82, 0, 0.15)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(26, 26); b.icon:SetPoint("LEFT", 4, 0); b.icon:SetTexture(ICONS[name])
    b.text = U.Text(b, "GameFontNormal"); b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0); b.text:SetText(name)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
    b:SetScript("OnClick", function() X.sec = name; HandiworkDB.section = name; HW:RefreshUI() end)
    X.btns[name] = b
  end

  local function Pane()
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", 140, 0)
    f:SetPoint("BOTTOMRIGHT")
    f.head = U.Text(f, "GameFontNormalLarge"); f.head:SetPoint("TOPLEFT", 4, -2)
    f.sub = U.Text(f, "GameFontHighlightSmall", 0.85, 0.85, 0.85)
    f.sub:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -4); f.sub:SetPoint("RIGHT", -6, 0); f.sub:SetJustifyH("LEFT")
    return f
  end

  -- Enchanting
  local e = Pane(); X.panes.Enchanting = e
  e.head:SetText("Disenchant or sell?")
  e.list = U.List(e, 40, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(30, 30); r.icon:SetPoint("LEFT", 2, 0)
    r.name = U.Text(r); r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, -1); r.name:SetPoint("RIGHT", -200, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.line2 = U.Text(r, "GameFontHighlightSmall", 0.75, 0.75, 0.75)
    r.line2:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2); r.line2:SetPoint("RIGHT", -200, 0)
    r.line2:SetJustifyH("LEFT"); r.line2:SetWordWrap(false)
    r.verdict = U.Text(r, "GameFontNormalSmall"); r.verdict:SetPoint("RIGHT", -96, 6); r.verdict:SetJustifyH("RIGHT")
    r.money = U.Text(r, "GameFontHighlightSmall"); r.money:SetPoint("RIGHT", -96, -8); r.money:SetJustifyH("RIGHT")
    -- the Disenchant button: a secure button, so it can cast for you
    local de = CreateFrame("Button", nil, r, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    de:SetSize(86, 22); de:SetPoint("RIGHT", -4, 0); de:SetText("Disenchant")
    de:RegisterForClicks((GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")) and "AnyDown" or "AnyUp")
    de:SetAttribute("type", "macro")
    de:HookScript("OnClick", function() C_Timer.After(1.5, function() HW:RefreshUI() end) end)
    r.de = de
    r:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if self.data.link then GameTooltip:SetHyperlink(self.data.link) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    r.icon:SetTexture(d.icon or HW:ItemIcon(d.id))
    r.name:SetText(d.link or HW:ItemName(d.id))
    local parts = {}
    for _, o in ipairs(d.de.out) do
      if o[2] >= 0.05 then parts[#parts + 1] = (o[3] == o[4] and o[3] or (o[3] .. "-" .. o[4])) .. " " .. HW:ItemName(o[1]) end
    end
    r.line2:SetText(table.concat(parts, ", ") .. ("  |cff999999(needs %d)|r"):format(d.de.skill))
    local sell = d.ah or d.vendor
    if d.value and (not sell or d.value > sell) then
      r.verdict:SetText("|cffb080ffDisenchant|r")
    elseif sell then
      r.verdict:SetText(d.ah and "|cff40ff40Sell at auction|r" or "|cffffd100Sell to vendor|r")
    else
      r.verdict:SetText("|cff999999No prices|r")
    end
    r.money:SetText(("DE %s  |  %s %s"):format(HW:Money(d.value), d.ah and "AH" or "vendor", HW:Money(sell)))
    if not InCombatLockdown() then
      local mine = HW:EnchantingSkill()
      local can = mine and mine >= d.de.skill
      r.de:SetAttribute("macrotext", can and ("/cast Disenchant\n/use %d %d"):format(d.bag, d.slot) or "")
      r.de:SetEnabled(can and true or false)
    end
  end)
  e.list.frame:SetPoint("TOPLEFT", 0, -44)
  e.list.frame:SetPoint("BOTTOMRIGHT", -24, 30)
  e.tips = U.MakeFrame("CheckButton", nil, e, { "UICheckButtonTemplate" })
  e.tips:SetSize(24, 24); e.tips:SetPoint("BOTTOMLEFT", 0, 2)
  local et = U.Text(e, "GameFontHighlightSmall"); et:SetPoint("LEFT", e.tips, "RIGHT", 0, 0); et:SetText("Show disenchant info on item tooltips")
  e.tips:SetScript("OnClick", function(self) HW:SetOpt("deTips", self:GetChecked() and true or false) end)

  -- Alchemy
  local a = Pane(); X.panes.Alchemy = a
  a.head:SetText("Alchemy")
  a.stone = U.Text(a, "GameFontHighlight"); a.stone:SetPoint("TOPLEFT", a.sub, "BOTTOMLEFT", 0, -10)
  a.stone:SetPoint("RIGHT", -6, 0); a.stone:SetJustifyH("LEFT")
  a.cdHead = U.Text(a, "GameFontNormal"); a.cdHead:SetPoint("TOPLEFT", 4, -170); a.cdHead:SetText("Transmutes and alchemy cooldowns")
  a.cds = U.Text(a, "GameFontHighlightSmall"); a.cds:SetPoint("TOPLEFT", a.cdHead, "BOTTOMLEFT", 0, -6)
  a.cds:SetPoint("RIGHT", -6, 0); a.cds:SetJustifyH("LEFT"); a.cds:SetJustifyV("TOP"); a.cds:SetHeight(150)
  local prof = U.Button(a, "Best alchemy profit", 160)
  prof:SetPoint("BOTTOMLEFT", 4, 4)
  prof:SetScript("OnClick", function() HW:ShowInPlanner("alchemy", "profit") end)
  local lvl = U.Button(a, "Leveling route", 130)
  lvl:SetPoint("LEFT", prof, "RIGHT", 8, 0)
  lvl:SetScript("OnClick", function() HW:OpenTab(5) end)

  -- Engineering
  local g = Pane(); X.panes.Engineering = g
  g.head:SetText("Gadgets, bombs and bots")
  g.list = U.List(g, 30, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", 2, 0)
    r.name = U.Text(r); r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.n = U.Text(r, "GameFontHighlightSmall"); r.n:SetPoint("RIGHT", -6, 0)
    r:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetItemByID, GameTooltip, self.data.id); GameTooltip:Show() end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    r.icon:SetTexture(HW:ItemIcon(d.id)); r.name:SetText(HW:ItemName(d.id)); r.n:SetText("x" .. d.count)
  end)
  g.list.frame:SetPoint("TOPLEFT", 0, -44)
  g.list.frame:SetPoint("BOTTOMRIGHT", -24, 30)
  g.cb = U.MakeFrame("CheckButton", nil, g, { "UICheckButtonTemplate" })
  g.cb:SetSize(24, 24); g.cb:SetPoint("BOTTOMLEFT", 0, 2)
  local gt = U.Text(g, "GameFontHighlightSmall"); gt:SetPoint("LEFT", g.cb, "RIGHT", 0, 0); gt:SetText("Show the gadget bar (drag it where you like)")
  g.cb:SetScript("OnClick", function(self) HW:SetOpt("gadgetBar", self:GetChecked() and true or false); HW:UpdateGadgetBar() end)

  -- Fishing
  local f = Pane(); X.panes.Fishing = f
  f.head:SetText("Fishing")
  f.info = U.Text(f, "GameFontHighlight"); f.info:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -10)
  f.info:SetPoint("RIGHT", -6, 0); f.info:SetJustifyH("LEFT")
  local rem = U.Button(f, "Remember fishing gear", 170)
  rem:SetPoint("TOPLEFT", 4, -170)
  rem:SetScript("OnClick", function() HW:RememberFishingGear(); HW:RefreshUI() end)
  local swap = U.Button(f, "Swap gear now", 130)
  swap:SetPoint("LEFT", rem, "RIGHT", 8, 0)
  swap:SetScript("OnClick", function() HW:SwapFishingGear() end)
  f.bar = U.MakeFrame("CheckButton", nil, f, { "UICheckButtonTemplate" })
  f.bar:SetSize(24, 24); f.bar:SetPoint("TOPLEFT", rem, "BOTTOMLEFT", -4, -12)
  local fbt = U.Text(f, "GameFontHighlightSmall"); fbt:SetPoint("LEFT", f.bar, "RIGHT", 0, 0); fbt:SetText("Fishing bar when a pole is in your hands")
  f.bar:SetScript("OnClick", function(self) HW:SetOpt("fishBar", self:GetChecked() and true or false); HW:UpdateFishingBar() end)
  f.always = U.MakeFrame("CheckButton", nil, f, { "UICheckButtonTemplate" })
  f.always:SetSize(24, 24); f.always:SetPoint("TOPLEFT", f.bar, "BOTTOMLEFT", 0, -4)
  local fat = U.Text(f, "GameFontHighlightSmall"); fat:SetPoint("LEFT", f.always, "RIGHT", 0, 0); fat:SetText("Show it all the time")
  f.always:SetScript("OnClick", function(self) HW:SetOpt("fishBarAlways", self:GetChecked() and true or false); HW:UpdateFishingBar() end)
  local how = U.Text(f, "GameFontHighlightSmall", 0.75, 0.75, 0.75)
  how:SetPoint("TOPLEFT", f.always, "BOTTOMLEFT", 4, -10); how:SetPoint("RIGHT", -6, 0); how:SetJustifyH("LEFT")
  how:SetText("To set up your gear: put on your fishing pole and any fishing gear, click Remember fishing gear. "
    .. "After that, Swap gear (here or on the fishing bar) switches you in and out. "
    .. "For a key to cast, open the game's Key Bindings and look under Handiwork.")

  -- Cooking and First Aid
  local c = Pane(); X.panes.Cooking = c
  c.head:SetText("What you can cook")
  c.list = MakeList(c, U)
  c.list.frame:SetPoint("TOPLEFT", 0, -44); c.list.frame:SetPoint("BOTTOMRIGHT", -24, 4)

  local fa = Pane(); X.panes["First Aid"] = fa
  fa.head:SetText("Bandages")
  fa.cloth = U.Text(fa, "GameFontHighlightSmall"); fa.cloth:SetPoint("TOPLEFT", fa.sub, "BOTTOMLEFT", 0, -6)
  fa.cloth:SetPoint("RIGHT", -6, 0); fa.cloth:SetJustifyH("LEFT")
  fa.list = MakeList(fa, U)
  fa.list.frame:SetPoint("TOPLEFT", 0, -70); fa.list.frame:SetPoint("BOTTOMRIGHT", -24, 4)

  X.sec = HandiworkDB.section or X.sec
end

-- ---------- refresh

function HW.RefreshSections()
  if not X.panes.Enchanting then return end
  for name, b in pairs(X.btns) do b.sel:SetShown(name == X.sec) end
  for name, pane in pairs(X.panes) do pane:SetShown(name == X.sec) end
  local me = HW:Me()
  local sec, pane = X.sec, X.panes[X.sec]

  if sec == "Enchanting" then
    if InCombatLockdown() then return end   -- its Disenchant buttons can only change out of combat
    local mine, best, bestName = HW:EnchantingSkill()
    pane.tips:SetChecked(HW:Opt("deTips", true))
    local items = HW:DisenchantableInBags()
    pane.list:SetData(items)
    if mine then
      pane.sub:SetText(("Your Enchanting: %d. %d items in your bags can be disenchanted. Prices: %s."):format(mine, #items,
        HW:HasAuctionator() and "Auctionator" or "vendor (install Auctionator for auction prices)"))
    else
      pane.sub:SetText(best and ("This character doesn't enchant; %s does (%d). Mail them anything marked Disenchant."):format(bestName, best)
        or "None of your characters has Enchanting yet. You can still see what things would disenchant into.")
    end

  elseif sec == "Alchemy" then
    local line, pf = ProfFor(me, "alchemy")
    pane.sub:SetText(pf and ("Your Alchemy: %d / %d."):format(pf.skill or 0, pf.max or 0) or "This character doesn't have Alchemy.")
    local who = {}
    for _, cc in ipairs(HW:Characters()) do
      local l = ProfFor(cc, "alchemy")
      for id in pairs(l and cc.recipes[l] or {}) do
        local r = HandiworkDB.recipes[id]
        if r and (r.name or ""):lower():find("philosopher", 1, true) then who[#who + 1] = HW.ClassColored(cc.name, cc.class) end
      end
    end
    local have = HW:Have(STONE)
    local mats = {}
    for _, m in ipairs(STONE_MATS) do
      local h = HW:Have(m[1])
      mats[#mats + 1] = ("%s%d %s|r (have %d)"):format(h >= m[2] and "|cff40ff40" or "|cffff8080", m[2], HW:ItemName(m[1]), h)
    end
    pane.stone:SetText(("|cffffd100Philosopher's Stone|r: transmutes need it in your bags.\n"
      .. "%s\nRecipe: Alchemy 225, sold by Alchemist Pestlezugg in Gadgetzan (Tanaris).\nKnown by: %s\nMakes from: %s")
      :format(have > 0 and ("|cff40ff40You have " .. have .. " stone" .. (have > 1 and "s" or "") .. "|r") or "|cffff8080No stone on any character yet|r",
        #who > 0 and table.concat(who, ", ") or "nobody yet", table.concat(mats, ", ")))
    local lines = {}
    for _, cc in ipairs(HW:Characters()) do
      local l = ProfFor(cc, "alchemy")
      for key, cd in pairs(cc.cooldowns or {}) do
        local id = tonumber(key:match("^r(%d+)$"))
        local r = id and HandiworkDB.recipes[id]
        if (r and r.line == l) or (cd.name or ""):lower():find("transmute", 1, true) then
          lines[#lines + 1] = ("%s  %s  %s"):format(HW.ClassColored(cc.name, cc.class), cd.name or "?", HW.ui.TimeLeft(cd.readyAt - time()))
        end
      end
    end
    pane.cds:SetText(#lines > 0 and table.concat(lines, "\n") or "No transmute cooldowns seen yet. They show up after you transmute once.")

  elseif sec == "Engineering" then
    local _, pf = ProfFor(me, "engineering")
    local list = HW:HW_GadgetsOrEmpty()
    pane.sub:SetText((pf and ("Your Engineering: %d / %d. "):format(pf.skill or 0, pf.max or 0) or "")
      .. (#list > 0 and "Click them on the gadget bar." or "No engineering gadgets in your bags. Open your Engineering window once so Handiwork knows what engineers make."))
    pane.list:SetData(list)
    pane.cb:SetChecked(HW:Opt("gadgetBar", true))

  elseif sec == "Fishing" then
    local _, pf = ProfFor(me, "fishing")
    local lure, bonus = HW:BestLure()
    local hasLure = HW:HasLure()
    local lines = {
      pf and ("Fishing: %d / %d"):format(pf.skill or 0, pf.max or 0) or "|cffff8080This character hasn't learned Fishing.|r",
      HW:HasPole() and ("|cff40ff40Pole in your hands.|r " .. (hasLure and "Lure on." or "|cffff8080No lure on it.|r")) or "No pole in your hands.",
      lure and ("Best lure in your bags: %s (+%d), %d of them."):format(HW:ItemName(lure), bonus, HW:ItemCount(lure)) or "No lures in your bags.",
      HandiworkCharDB.fishGear and "Fishing gear remembered." or "|cffffd100Fishing gear not set up yet.|r",
      HandiworkCharDB.fishingOn and "You're in your fishing gear now." or "",
    }
    pane.info:SetText(table.concat(lines, "\n"))
    pane.sub:SetText("")
    pane.bar:SetChecked(HW:Opt("fishBar", true))
    pane.always:SetChecked(HW:Opt("fishBarAlways", false))

  elseif sec == "Cooking" then
    local rows = CanMakeRows("cooking", true)
    pane.sub:SetText(rows and "Buff foods first. Counts use this character's bags and bank; \"with alts\" counts everyone." or "This character doesn't have Cooking.")
    pane.list:SetData(rows or {})

  elseif sec == "First Aid" then
    local rows = CanMakeRows("first aid", false)
    pane.sub:SetText(rows and "Bandages you can make now, and with your alts' cloth." or "This character doesn't have First Aid.")
    local parts = {}
    for _, id in ipairs(CLOTH) do
      local n = HW:Have(id)
      if n > 0 then parts[#parts + 1] = n .. " " .. HW:ItemName(id) end
    end
    pane.cloth:SetText("Cloth on your characters: " .. (#parts > 0 and table.concat(parts, ", ") or "none"))
    pane.list:SetData(rows or {})
  end
end
