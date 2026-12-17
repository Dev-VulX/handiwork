-- Handiwork: the two button bars.
--   Gadget bar (Engineering): a button for every engineering gadget, bomb and bot in your bags,
--     with its cooldown and count. Click to use. Movable; it rebuilds itself out of combat.
--   Fishing bar: Cast, apply your best lure to the pole, and swap into / out of your fishing gear.
--     It shows when a fishing pole is in your hands (or always, if you tick that), and warns when
--     the pole has no lure on it. "Cast fishing" can also go on a key in Key Bindings > Handiwork.
-- The game only lets add-ons change these buttons out of combat, so changes wait until combat ends.

local _, HW = ...

local function UseKeyDown()
  return GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") and true or false
end

local function SecureButton(name, parent, size)
  local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
  b:SetSize(size, size)
  b:RegisterForClicks(UseKeyDown() and "AnyDown" or "AnyUp")
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints()
  b:SetNormalTexture("Interface\\Buttons\\UI-Quickslot2")
  local nt = b:GetNormalTexture()
  if nt then nt:ClearAllPoints(); nt:SetPoint("TOPLEFT", -size * 0.3, size * 0.3); nt:SetPoint("BOTTOMRIGHT", size * 0.3, -size * 0.3) end
  b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate"); b.cd:SetAllPoints()
  b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal"); b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  return b
end

local function Holder(name, label, posKey, default)
  local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(40, 40)
  f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0, 0, 0, 0.6); f:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
  end
  local pos = HandiworkDB[posKey]
  if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint(unpack(default)) end
  f:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    HandiworkDB[posKey] = { p, rp, x, y }
  end)
  f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.label:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 4, 0)
  f.label:SetText(label)
  return f
end

local function Tip(b, fn)
  b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); fn(self); GameTooltip:Show() end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function SetCooldown(b, itemID)
  local start, dur
  if C_Container and C_Container.GetItemCooldown then start, dur = C_Container.GetItemCooldown(itemID)
  elseif GetItemCooldown then start, dur = GetItemCooldown(itemID) end
  if start and dur and dur > 1.5 then b.cd:SetCooldown(start, dur) else b.cd:Clear() end
end

local pending = false
local function AfterCombat()
  pending = true
end
HW:On("PLAYER_REGEN_ENABLED", function()
  if pending then pending = false; HW:Safe("gadget bar", HW.UpdateGadgetBar, HW); HW:Safe("fishing bar", HW.UpdateFishingBar, HW) end
end)

-- ---------- gadget bar

local function IsEngineering(name) return (name or ""):lower():find("engineering", 1, true) end

-- Engineering-made items you can use, in your bags: { id, count }
function HW:Gadgets()
  local made = {}
  for _, r in pairs(HandiworkDB.recipes or {}) do
    if r.out then
      for _, c in pairs(HandiworkDB.chars or {}) do
        local pf = c.profs and c.profs[r.line]
        if pf and IsEngineering(pf.name) then made[r.out] = true break end
      end
    end
  end
  local list = {}
  for id in pairs(made) do
    local n = self:ItemCount(id)
    local spell = C_Item and C_Item.GetItemSpell and C_Item.GetItemSpell(id)
    if n > 0 and spell then list[#list + 1] = { id = id, count = n } end
  end
  table.sort(list, function(a, b) return HW:ItemName(a.id) < HW:ItemName(b.id) end)
  return list
end

local gbar
function HW:UpdateGadgetBar()
  if InCombatLockdown() then return AfterCombat() end
  local list = self:HW_GadgetsOrEmpty()
  if not self:Opt("gadgetBar", true) or #list == 0 then if gbar then gbar:Hide() end return end
  if not gbar then
    gbar = Holder("HandiworkGadgetBar", "Gadgets", "gadgetPos", { "CENTER", 0, -200 })
    gbar.buttons = {}
  end
  for i, g in ipairs(list) do
    local b = gbar.buttons[i]
    if not b then
      b = SecureButton("HandiworkGadget" .. i, gbar, 32)
      gbar.buttons[i] = b
      Tip(b, function(self) pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID) end)
    end
    b:ClearAllPoints()
    b:SetPoint("LEFT", gbar, "LEFT", 6 + (i - 1) * 36, 0)
    b:SetAttribute("type", "item")
    b:SetAttribute("item", "item:" .. g.id)
    b.itemID = g.id
    b.icon:SetTexture(self:ItemIcon(g.id))
    b.count:SetText(g.count > 1 and g.count or "")
    SetCooldown(b, g.id)
    b:Show()
  end
  for i = #list + 1, #gbar.buttons do gbar.buttons[i]:Hide() end
  gbar:SetSize(12 + #list * 36 - 4, 44)
  gbar:Show()
end
function HW:HW_GadgetsOrEmpty() local ok, l = pcall(self.Gadgets, self) return ok and l or {} end

-- ---------- fishing

local LURES = {   -- best first
  { 6533, 100 },  -- Aquadynamic Fish Attractor
  { 7307, 75 },   -- Flesh Eating Worm
  { 6532, 75 },   -- Bright Baubles
  { 6811, 50 },   -- Aquadynamic Fish Lens
  { 6530, 50 },   -- Nightcrawlers
  { 6529, 25 },   -- Shiny Bauble
}

function HW:BestLure()
  for _, l in ipairs(LURES) do
    if self:ItemCount(l[1]) > 0 then return l[1], l[2] end
  end
end

function HW:HasPole()
  local id = GetInventoryItemID and GetInventoryItemID("player", 16)
  if not id then return false end
  local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  local ok, _, _, _, _, _, classID, subID = pcall(get, id)
  return ok and classID == 2 and subID == 20
end

function HW:HasLure()
  local f = (C_Item and C_Item.GetWeaponEnchantInfo) or GetWeaponEnchantInfo
  if not f then return nil end
  local ok, has = pcall(f)
  if not ok then return nil end
  return has and true or false
end

local SLOTS = { 1, 3, 5, 6, 7, 8, 9, 10, 15, 16, 17 }   -- head, shoulder, chest, waist, legs, feet, wrist, hands, back, main, off

function HW:RememberFishingGear()
  HandiworkCharDB.fishGear = {}
  for _, s in ipairs(SLOTS) do HandiworkCharDB.fishGear[s] = GetInventoryItemLink("player", s) end
  self:Log("Fishing gear remembered.")
  self:Say("Remembered what you're wearing as your fishing gear.")
end

local function Equip(link)
  if not link then return end
  local f = (C_Item and C_Item.EquipItemByName) or EquipItemByName
  if f then pcall(f, link) end
end

function HW:SwapFishingGear()
  if InCombatLockdown() then return self:Say("Can't change gear in combat.") end
  local fish = HandiworkCharDB.fishGear
  if not fish then return self:Say("Put on your fishing gear first, then click Remember fishing gear.") end
  if HandiworkCharDB.fishingOn then
    for _, link in pairs(HandiworkCharDB.normalGear or {}) do Equip(link) end
    HandiworkCharDB.fishingOn = false
    self:Log("Swapped back to normal gear.")
  else
    HandiworkCharDB.normalGear = {}
    for _, s in ipairs(SLOTS) do HandiworkCharDB.normalGear[s] = GetInventoryItemLink("player", s) end
    for _, link in pairs(fish) do Equip(link) end
    HandiworkCharDB.fishingOn = true
    self:Log("Swapped into fishing gear.")
  end
  C_Timer.After(1, function() HW:Safe("fishing bar", HW.UpdateFishingBar, HW) end)
end

local fbar
function HW:UpdateFishingBar()
  if InCombatLockdown() then return AfterCombat() end
  local want = self:Opt("fishBar", true) and (self:HasPole() or self:Opt("fishBarAlways", false))
  if not fbar then
    fbar = Holder("HandiworkFishingBar", "Fishing", "fishPos", { "CENTER", 0, -150 })
    fbar.cast = SecureButton("HandiworkFishCast", fbar, 36)
    fbar.cast:SetPoint("LEFT", 6, 0)
    fbar.cast:SetAttribute("type", "spell")
    fbar.cast:SetAttribute("spell", (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(7620)) or "Fishing")
    fbar.cast.icon:SetTexture("Interface\\Icons\\Trade_Fishing")
    Tip(fbar.cast, function() GameTooltip:AddLine("Cast"); GameTooltip:AddLine("You can also put this on a key: Key Bindings > Handiwork.", 1, 1, 1, true) end)

    fbar.lure = SecureButton("HandiworkFishLure", fbar, 36)
    fbar.lure:SetPoint("LEFT", fbar.cast, "RIGHT", 4, 0)
    fbar.lure:SetAttribute("type", "macro")
    Tip(fbar.lure, function(self)
      if self.itemID then pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID); GameTooltip:AddLine("Click to put it on your pole.", 0.4, 1, 0.4)
      else GameTooltip:AddLine("No lure in your bags") end
    end)

    fbar.swap = CreateFrame("Button", "HandiworkFishSwap", fbar)
    fbar.swap:SetSize(36, 36)
    fbar.swap:SetPoint("LEFT", fbar.lure, "RIGHT", 4, 0)
    fbar.swap.icon = fbar.swap:CreateTexture(nil, "ARTWORK"); fbar.swap.icon:SetAllPoints()
    fbar.swap.icon:SetTexture("Interface\\Icons\\INV_Fishingpole_02")
    fbar.swap:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    fbar.swap:SetScript("OnClick", function() HW:SwapFishingGear() end)
    Tip(fbar.swap, function()
      GameTooltip:AddLine(HandiworkCharDB.fishingOn and "Back to normal gear" or "Into fishing gear")
      if not HandiworkCharDB.fishGear then GameTooltip:AddLine("Set it up in Handiwork > Professions > Fishing.", 1, 1, 1, true) end
    end)

    fbar.warn = fbar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fbar.warn:SetPoint("TOP", fbar, "BOTTOM", 0, -2)
    fbar:SetSize(128, 48)
  end
  local lure, bonus = self:BestLure()
  fbar.lure.itemID = lure
  if lure then
    fbar.lure:SetAttribute("macrotext", "/use item:" .. lure .. "\n/use 16")
    fbar.lure.icon:SetTexture(self:ItemIcon(lure)); fbar.lure.icon:SetDesaturated(false)
    fbar.lure.count:SetText(self:ItemCount(lure))
  else
    fbar.lure:SetAttribute("macrotext", "")
    fbar.lure.icon:SetTexture("Interface\\Icons\\INV_Misc_Orb_03"); fbar.lure.icon:SetDesaturated(true)
    fbar.lure.count:SetText("")
  end
  local hasLure = self:HasLure()
  if self:HasPole() and hasLure == false then
    fbar.warn:SetText(lure and "|cffff6060No lure on your pole|r" or "|cffff9060No lure (none in bags)|r")
  else
    fbar.warn:SetText("")
  end
  fbar:SetShown(want and true or false)
end

-- ---------- events

local t
local function Soon()
  if t then return end
  t = true
  C_Timer.After(0.5, function()
    t = nil
    HW:Safe("gadget bar", HW.UpdateGadgetBar, HW)
    HW:Safe("fishing bar", HW.UpdateFishingBar, HW)
  end)
end
HW:On("BAG_UPDATE_DELAYED", Soon)
HW:On("PLAYER_EQUIPMENT_CHANGED", Soon)
HW:On("UNIT_INVENTORY_CHANGED", function(_, unit) if unit == "player" then Soon() end end)
HW:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(4, Soon) end)
HW:On("SPELL_UPDATE_COOLDOWN", function()
  if gbar and gbar:IsShown() then for _, b in ipairs(gbar.buttons) do if b:IsShown() and b.itemID then SetCooldown(b, b.itemID) end end end
end)
if C_Timer.NewTicker then C_Timer.NewTicker(15, function() if fbar and fbar:IsShown() then HW:Safe("fishing bar", HW.UpdateFishingBar, HW) end end) end

-- Key Bindings > Handiwork
BINDING_HEADER_HANDIWORK = "Handiwork"
_G["BINDING_NAME_CLICK HandiworkFishCast:LeftButton"] = "Cast fishing"
_G["BINDING_NAME_CLICK HandiworkFishLure:LeftButton"] = "Put a lure on your pole"

function HW:BarsReport()
  local lure = self:BestLure()
  return ("Bars: gadget %s (%d gadgets), fishing %s (pole %s, lure on %s, best lure %s, gear %s). Key-down casting: %s.")
    :format(tostring(self:Opt("gadgetBar", true)), #self:HW_GadgetsOrEmpty(), tostring(self:Opt("fishBar", true)),
      tostring(self:HasPole()), tostring(self:HasLure()), tostring(lure), HandiworkCharDB.fishGear and "saved" or "not saved",
      tostring(UseKeyDown()))
end
