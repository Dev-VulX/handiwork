-- Handiwork: the window, the minimap button and the debug log window.
-- Open it from the minimap button, the add-on button by the minimap, or /handiwork.

local _, HW = ...

local GOLD = { 0.85, 0.70, 0.45 }

local function MakeFrame(kind, name, parent, templates)
  for _, t in ipairs(templates) do
    local ok, fr = pcall(CreateFrame, kind, name, parent, t)
    if ok and fr then return fr end
  end
  return CreateFrame(kind, name, parent)
end

local function Text(parent, size, r, g, b)
  local fs = parent:CreateFontString(nil, "OVERLAY", size == "big" and "GameFontNormalLarge"
    or size == "small" and "GameFontHighlightSmall" or "GameFontHighlight")
  if r then fs:SetTextColor(r, g, b) end
  return fs
end

local function Button(parent, label, width)
  local b = MakeFrame("Button", nil, parent, { "UIPanelButtonTemplate" })
  b:SetSize(width or 110, 24)
  b:SetText(label)
  return b
end

-- ---------------- main window

local win
local rows = {}

local function BuildWindow()
  win = MakeFrame("Frame", "HandiworkFrame", UIParent, { "BasicFrameTemplateWithInset", "BackdropTemplate" })
  win:SetSize(380, 200)
  win:SetPoint("CENTER")
  win:SetFrameStrata("HIGH")
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    HandiworkDB.winPos = { p, rp, x, y }
  end)
  win:SetClampedToScreen(true)
  tinsert(UISpecialFrames, "HandiworkFrame")  -- Escape closes it
  if HandiworkDB.winPos then
    local p = HandiworkDB.winPos
    win:ClearAllPoints()
    win:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  end

  local title = win.TitleText or Text(win)
  if not win.TitleText then title:SetPoint("TOP", 0, -6) end
  title:SetText("Handiwork")

  local head = Text(win, "big")
  head:SetPoint("TOPLEFT", 18, -34)
  head:SetText("Tracking")

  local auto = MakeFrame("CheckButton", nil, win, { "UICheckButtonTemplate" })
  auto:SetPoint("TOPLEFT", 14, -56)
  auto:SetSize(26, 26)
  local autoText = Text(win)
  autoText:SetPoint("LEFT", auto, "RIGHT", 2, 0)
  autoText:SetText("Keep my tracking turned on")
  auto:SetScript("OnClick", function(self)
    HW.TrackingSettings().auto = self:GetChecked() and true or false
    HW:Log("Auto tracking " .. (self:GetChecked() and "on" or "off") .. ".")
    if self:GetChecked() then HW:CheckTracking("turned auto on", true) end
    HW:RefreshUI()
  end)
  win.auto = auto

  local colMain = Text(win, "small", unpack(GOLD))
  colMain:SetPoint("TOPRIGHT", -96, -88)
  colMain:SetText("Use it")
  win.colMain = colMain
  local colCat = Text(win, "small", unpack(GOLD))
  colCat:SetPoint("TOPRIGHT", -24, -88)
  colCat:SetText("Cat Form")
  win.colCat = colCat

  local status = Text(win, "small", 0.8, 0.8, 0.8)
  status:SetJustifyH("LEFT")
  status:SetWidth(340)
  win.status = status

  local check = Button(win, "Check now", 100)
  check:SetPoint("BOTTOMLEFT", 14, 12)
  check:SetScript("OnClick", function() HW:CheckTracking("Check now button", true); HW:RefreshUI() end)

  local dbg = Button(win, "Debug log", 100)
  dbg:SetPoint("BOTTOMRIGHT", -14, 12)
  dbg:SetScript("OnClick", function() HW:ToggleDebug() end)

  local mm = MakeFrame("CheckButton", nil, win, { "UICheckButtonTemplate" })
  mm:SetSize(22, 22)
  mm:SetPoint("BOTTOM", -40, 13)
  local mmText = Text(win, "small")
  mmText:SetPoint("LEFT", mm, "RIGHT", 0, 0)
  mmText:SetText("Minimap button")
  mm:SetScript("OnClick", function(self)
    HandiworkDB.hideMinimap = not self:GetChecked()
    HW:UpdateMinimapButton()
  end)
  win.mm = mm

  win:SetScript("OnShow", function() HW:RefreshUI() end)
  win:Hide()
end

local function Row(i)
  if rows[i] then return rows[i] end
  local r = CreateFrame("Frame", nil, win)
  r:SetSize(344, 26)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(22, 22)
  r.icon:SetPoint("LEFT", 2, 0)
  r.name = Text(r)
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
  r.on = Text(r, "small", 0.3, 1, 0.3)
  r.on:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
  r.main = MakeFrame("CheckButton", nil, r, { "UIRadioButtonTemplate", "UICheckButtonTemplate" })
  r.main:SetSize(18, 18)
  r.main:SetPoint("RIGHT", -88, 0)
  r.cat = MakeFrame("CheckButton", nil, r, { "UIRadioButtonTemplate", "UICheckButtonTemplate" })
  r.cat:SetSize(18, 18)
  r.cat:SetPoint("RIGHT", -24, 0)
  r.main:SetScript("OnClick", function()
    HW:PickTracking("main", r.key); HW:RefreshUI()
  end)
  r.cat:SetScript("OnClick", function()
    local s = HW.TrackingSettings()
    HW:PickTracking("cat", (s.cat == r.key) and nil or r.key)  -- click again to clear
    HW:RefreshUI()
  end)
  rows[i] = r
  return r
end

function HW:RefreshUI()
  if not win or not win:IsShown() then return end
  local s = self.TrackingSettings()
  local druid = self:IsDruid()
  win.auto:SetChecked(s.auto)
  win.mm:SetChecked(not HandiworkDB.hideMinimap)
  win.colCat:SetShown(druid)

  local list = self:TrackingList()
  for _, r in ipairs(rows) do r:Hide() end
  local y = -104
  for i, info in ipairs(list) do
    local r = Row(i)
    r.key = info.spellID or info.name
    r:SetPoint("TOPLEFT", 16, y)
    r.icon:SetTexture(info.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
    r.name:SetText(info.name or "?")
    r.on:SetText(info.active and "on" or "")
    r.main:SetChecked(s.main == r.key)
    r.cat:SetChecked(s.cat == r.key)
    r.cat:SetShown(druid)
    r:Show()
    y = y - 28
  end
  if #list == 0 then
    win.status:SetText("This character has no tracking to pick yet. Learn Herbalism, Mining, or a class tracking first.")
  else
    local log = HandiworkDB.log
    win.status:SetText(log[#log] and log[#log]:gsub("^%S+%s+%S+%s+", "") or "")
  end
  win.status:ClearAllPoints()
  win.status:SetPoint("TOPLEFT", 18, y - 8)
  win:SetHeight(-y + 90)
end

HW.OnLogChanged = function() if win and win:IsShown() then HW:RefreshUI() end end

function HW:Toggle()
  if not win then BuildWindow() end
  win:SetShown(not win:IsShown())
end

-- ---------------- debug log window (select all + Ctrl+C to copy)

local dbgWin
function HW:ToggleDebug()
  if not dbgWin then
    dbgWin = MakeFrame("Frame", "HandiworkDebugFrame", UIParent, { "BasicFrameTemplateWithInset", "BackdropTemplate" })
    dbgWin:SetSize(560, 400)
    dbgWin:SetPoint("CENTER", 60, -40)
    dbgWin:SetFrameStrata("DIALOG")
    dbgWin:SetMovable(true); dbgWin:EnableMouse(true)
    dbgWin:RegisterForDrag("LeftButton")
    dbgWin:SetScript("OnDragStart", dbgWin.StartMoving)
    dbgWin:SetScript("OnDragStop", dbgWin.StopMovingOrSizing)
    tinsert(UISpecialFrames, "HandiworkDebugFrame")
    local t = dbgWin.TitleText or Text(dbgWin)
    if not dbgWin.TitleText then t:SetPoint("TOP", 0, -6) end
    t:SetText("Handiwork debug log")

    local hint = Text(dbgWin, "small", 0.8, 0.8, 0.8)
    hint:SetPoint("TOPLEFT", 16, -30)
    hint:SetText("It's all selected: press Ctrl+C to copy, then paste it to Claude.")

    local sf = MakeFrame("ScrollFrame", nil, dbgWin, { "UIPanelScrollFrameTemplate" })
    sf:SetPoint("TOPLEFT", 14, -48)
    sf:SetPoint("BOTTOMRIGHT", -34, 44)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(500)
    eb:SetScript("OnEscapePressed", function() dbgWin:Hide() end)
    sf:SetScrollChild(eb)
    dbgWin.eb = eb

    local clear = Button(dbgWin, "Clear log", 100)
    clear:SetPoint("BOTTOMLEFT", 14, 12)
    clear:SetScript("OnClick", function()
      wipe(HandiworkDB.log); HW:Log("Log cleared."); HW:FillDebug()
    end)
    local refresh = Button(dbgWin, "Refresh", 100)
    refresh:SetPoint("BOTTOMRIGHT", -14, 12)
    refresh:SetScript("OnClick", function() HW:FillDebug() end)
    dbgWin:SetScript("OnShow", function() HW:FillDebug() end)
    dbgWin:Hide()
  end
  dbgWin:SetShown(not dbgWin:IsShown())
end

function HW:FillDebug()
  if not dbgWin then return end
  dbgWin.eb:SetText(self:Report())
  dbgWin.eb:SetFocus()
  dbgWin.eb:HighlightText()
end

-- ---------------- minimap button

local mmb
function HW:UpdateMinimapButton()
  if HandiworkDB.hideMinimap then if mmb then mmb:Hide() end return end
  if not mmb then
    mmb = CreateFrame("Button", "HandiworkMinimapButton", Minimap)
    mmb:SetSize(31, 31)
    mmb:SetFrameStrata("MEDIUM")
    mmb:SetFrameLevel(8)
    mmb:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = mmb:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 7, -5)
    icon:SetTexture("Interface\\Icons\\Trade_Herbalism")
    local border = mmb:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local function Place()
      local a = math.rad(HandiworkDB.minimapAngle or 200)
      mmb:ClearAllPoints()
      mmb:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
    end
    Place()
    mmb:RegisterForDrag("LeftButton")
    mmb:SetScript("OnDragStart", function(self)
      self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local sc = Minimap:GetEffectiveScale()
        HandiworkDB.minimapAngle = math.deg(math.atan2(cy / sc - my, cx / sc - mx))
        Place()
      end)
    end)
    mmb:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mmb:SetScript("OnClick", function() HW:Toggle() end)
    mmb:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine("Handiwork")
      GameTooltip:AddLine("Click to open. Drag to move.", 1, 1, 1)
      GameTooltip:Show()
    end)
    mmb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  mmb:Show()
end

function Handiwork_OnCompartmentClick() HW:Toggle() end

HW:AfterLoad(function()
  HW:UpdateMinimapButton()
  SLASH_HANDIWORK1 = "/handiwork"
  SLASH_HANDIWORK2 = "/hw"
  SlashCmdList.HANDIWORK = function() HW:Toggle() end
end)
