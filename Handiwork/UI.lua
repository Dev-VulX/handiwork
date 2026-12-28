-- Handiwork: the window (Blizzard style, with tabs), the minimap button, and the debug log.
-- Open it from the minimap button or the add-on button by the minimap.

local _, HW = ...

local GOLD = { 1, 0.82, 0 }
local DIFF = {            -- recipe colors, same as the game's
  [0] = { 1, 0.5, 0.25 },   -- orange: always a skill-up
  [1] = { 1, 1, 0 },        -- yellow: usually
  [2] = { 0.25, 0.75, 0.25 }, -- green: sometimes
  [3] = { 0.55, 0.55, 0.55 }, -- gray: never
}

-- ---------------- small builders

local function MakeFrame(kind, name, parent, templates)
  for _, t in ipairs(templates) do
    local ok, fr = pcall(CreateFrame, kind, name, parent, t)
    if ok and fr then return fr end
  end
  return CreateFrame(kind, name, parent)
end

local function Text(parent, font, r, g, b)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  if r then fs:SetTextColor(r, g, b) end
  return fs
end

local function Button(parent, label, width)
  local b = MakeFrame("Button", nil, parent, { "UIPanelButtonTemplate" })
  b:SetSize(width or 110, 22)
  b:SetText(label)
  return b
end

local function ClassColored(name, class)
  local c = class and (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class)
    or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
  if c and c.WrapTextInColorCode then return c:WrapTextInColorCode(name) end
  if c and c.colorStr then return "|c" .. c.colorStr .. name .. "|r" end
  return name
end
HW.ClassColored = ClassColored

local function TimeLeft(sec)
  if sec <= 0 then return "|cff40ff40Ready|r" end
  local d, h, m = math.floor(sec / 86400), math.floor(sec % 86400 / 3600), math.floor(sec % 3600 / 60)
  if d > 0 then return ("%dd %dh"):format(d, h) end
  if h > 0 then return ("%dh %dm"):format(h, m) end
  return ("%dm"):format(math.max(m, 1))
end

-- Drop-down menu (Blizzard's own). opts() returns { {text=, value=}, ... }.
local function Dropdown(parent, width, opts, getSel, setSel, emptyText)
  local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  if ok and dd and dd.SetupMenu then
    dd:SetWidth(width)
    if dd.SetDefaultText then dd:SetDefaultText(emptyText or "") end
    dd:SetupMenu(function(_, root)
      for _, o in ipairs(opts()) do
        root:CreateRadio(o.text, function() return getSel() == o.value end, function() setSel(o.value) end)
      end
    end)
    dd.Refresh = function(self) if self.GenerateMenu then self:GenerateMenu() end end
    return dd
  end
  -- Fallback: a button that steps through the choices.
  HW:Log("Drop-down template missing; using step buttons instead.")
  local b = Button(parent, emptyText or "", width)
  b.Refresh = function(self)
    for _, o in ipairs(opts()) do if o.value == getSel() then return self:SetText(o.text) end end
    self:SetText(emptyText or "")
  end
  b:SetScript("OnClick", function(self)
    local list, cur = opts(), getSel()
    for i, o in ipairs(list) do
      if o.value == cur then local n = list[i % #list + 1]; setSel(n.value); return self:Refresh() end
    end
    if list[1] then setSel(list[1].value) end
    self:Refresh()
  end)
  return b
end

-- Scrolling list with pooled rows. build(row) once per row, fill(row, data) per refresh.
local function List(parent, rowHeight, build, fill)
  local sf = MakeFrame("ScrollFrame", nil, parent, { "UIPanelScrollFrameTemplate", "ScrollFrameTemplate" })
  local content = CreateFrame("Frame", nil, sf)
  content:SetSize(1, 1)
  sf:SetScrollChild(content)
  local rows = {}
  local L = { frame = sf, content = content }
  function L:SetData(data)
    local w = sf:GetWidth()
    if not w or w < 10 then w = 500 end
    content:SetWidth(w)
    for i, d in ipairs(data) do
      local r = rows[i]
      if not r then
        r = CreateFrame("Button", nil, content)
        r:SetHeight(rowHeight)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
        r:SetPoint("RIGHT", content, "RIGHT")
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.06)
        build(r)
        rows[i] = r
      end
      r.data = d
      fill(r, d)
      r:Show()
    end
    for i = #data + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(1, #data * rowHeight))
  end
  return L
end

-- The other tab files (Planner, Smelting) build with the same pieces.
HW.ui = { MakeFrame = MakeFrame, Text = Text, Button = Button, Dropdown = Dropdown, List = List,
  TimeLeft = TimeLeft, DIFF = DIFF, GOLD = GOLD }

-- ---------------- main window

local win, panels, tabs = nil, {}, {}
local TAB_NAMES = { "Tracking", "Characters", "Recipes", "Planner", "Leveling", "Smelting", "Gathering", "Professions", "Cooldowns" }

local ShowTab
function HW:OpenTab(i)
  if not win then self:Toggle() elseif not win:IsShown() then win:Show() end
  ShowTab(i)
end

function ShowTab(i)
  HandiworkDB.tab = i
  for n, p in ipairs(panels) do p:SetShown(n == i) end
  if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, win, i) end
  HW:RefreshUI()
end

local BuildTracking, BuildCharacters, BuildRecipes, BuildCooldowns

local function BuildWindow()
  win = MakeFrame("Frame", "HandiworkFrame", UIParent, { "ButtonFrameTemplate", "PortraitFrameTemplate", "BasicFrameTemplateWithInset" })
  win:SetSize(840, 540)
  win:SetPoint("CENTER")
  win:SetFrameStrata("HIGH")
  win:SetToplevel(true)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetClampedToScreen(true)
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    HandiworkDB.winPos = { p, rp, x, y }
  end)
  tinsert(UISpecialFrames, "HandiworkFrame")
  if HandiworkDB.winPos then
    local p = HandiworkDB.winPos
    win:ClearAllPoints()
    win:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  end
  if not win.CloseButton then
    local close = MakeFrame("Button", nil, win, { "UIPanelCloseButtonDefaultAnchors", "UIPanelCloseButton" })
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() win:Hide() end)
  end
  if win.SetTitle then win:SetTitle("Handiwork") else
    local t = win.TitleText or Text(win, "GameFontNormal")
    t:SetPoint("TOP", 0, -5); t:SetText("Handiwork")
  end
  if win.SetPortraitToAsset then pcall(win.SetPortraitToAsset, win, "Interface\\Icons\\Trade_BlackSmithing") end
  if win.Inset and win.Inset.SetPoint then
    win.Inset:ClearAllPoints()
    win.Inset:SetPoint("TOPLEFT", 4, -60)
    win.Inset:SetPoint("BOTTOMRIGHT", -6, 26)
  end
  local body = CreateFrame("Frame", nil, win)
  body:SetPoint("TOPLEFT", 10, -64)
  body:SetPoint("BOTTOMRIGHT", -12, 30)
  win.body = body

  -- tabs along the bottom, like Blizzard's windows
  win.Tabs = {}
  for i, name in ipairs(TAB_NAMES) do
    local tab = MakeFrame("Button", "HandiworkFrameTab" .. i, win, { "PanelTabButtonTemplate", "UIPanelButtonTemplate" })
    tab:SetID(i)
    tab:SetText(name)
    if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) else tab:SetSize(100, 24) end
    if i == 1 then tab:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 12, 2)
    else tab:SetPoint("TOPLEFT", win.Tabs[i - 1], "TOPRIGHT", 3, 0) end
    tab:SetScript("OnClick", function() PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB or 841); ShowTab(i) end)
    win.Tabs[i] = tab
    tabs[i] = tab
  end
  if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, win, #TAB_NAMES) end

  for i = 1, #TAB_NAMES do
    local p = CreateFrame("Frame", nil, body)
    p:SetAllPoints()
    p:Hide()
    panels[i] = p
  end
  BuildTracking(panels[1])
  BuildCharacters(panels[2])
  BuildRecipes(panels[3])
  HW.BuildPlanner(panels[4])
  HW.BuildLeveling(panels[5])
  HW.BuildSmelting(panels[6])
  HW.BuildGathering(panels[7])
  HW.BuildSections(panels[8])
  BuildCooldowns(panels[9])

  -- always-there buttons at the bottom
  local dbg = Button(win, "Debug log", 100)
  dbg:SetPoint("BOTTOMRIGHT", -8, 4)
  dbg:SetScript("OnClick", function() HW:ToggleDebug() end)

  win:SetScript("OnShow", function() ShowTab(HandiworkDB.tab or 1) end)
  win:Hide()
end

-- ---------------- Tracking tab

local trk = {}
function BuildTracking(p)
  local head = Text(p, "GameFontNormalLarge")
  head:SetPoint("TOPLEFT", 6, -4)
  head:SetText("Tracking")
  local sub = Text(p, "GameFontHighlightSmall", 0.8, 0.8, 0.8)
  sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
  sub:SetText("Turned on for you after login, death and combat. Picked from your professions until you choose.")

  local auto = MakeFrame("CheckButton", nil, p, { "UICheckButtonTemplate" })
  auto:SetSize(26, 26)
  auto:SetPoint("TOPLEFT", 2, -44)
  local autoText = Text(p)
  autoText:SetPoint("LEFT", auto, "RIGHT", 2, 0)
  autoText:SetText("Keep my tracking turned on")
  auto:SetScript("OnClick", function(self)
    HW.TrackingSettings().auto = self:GetChecked() and true or false
    HW:Log("Auto tracking " .. (self:GetChecked() and "on" or "off") .. ".")
    if self:GetChecked() then HW:CheckTracking("turned auto on", true) end
    HW:RefreshUI()
  end)
  trk.auto = auto

  trk.colMain = Text(p, "GameFontNormalSmall")
  trk.colMain:SetPoint("TOPRIGHT", -100, -80)
  trk.colMain:SetText("Use it")
  trk.colCat = Text(p, "GameFontNormalSmall")
  trk.colCat:SetPoint("TOPRIGHT", -20, -80)
  trk.colCat:SetText("Cat Form")

  trk.list = List(p, 28, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", 4, 0)
    r.name = Text(r); r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.on = Text(r, "GameFontHighlightSmall", 0.3, 1, 0.3); r.on:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
    r.main = MakeFrame("CheckButton", nil, r, { "UIRadioButtonTemplate", "UICheckButtonTemplate" })
    r.main:SetSize(18, 18); r.main:SetPoint("RIGHT", -98, 0)
    r.cat = MakeFrame("CheckButton", nil, r, { "UIRadioButtonTemplate", "UICheckButtonTemplate" })
    r.cat:SetSize(18, 18); r.cat:SetPoint("RIGHT", -30, 0)
    r.main:SetScript("OnClick", function() HW:PickTracking("main", r.key); HW:RefreshUI() end)
    r.cat:SetScript("OnClick", function()
      local s = HW.TrackingSettings()
      HW:PickTracking("cat", (s.cat == r.key) and nil or r.key)  -- click again to clear
      HW:RefreshUI()
    end)
  end, function(r, info)
    local s = HW.TrackingSettings()
    r.key = info.spellID or info.name
    r.icon:SetTexture(info.texture or 134400)
    r.name:SetText(info.name or "?")
    r.on:SetText(info.active and "on" or "")
    r.main:SetChecked(s.main == r.key)
    r.cat:SetChecked(s.cat == r.key)
    r.cat:SetShown(HW:IsDruid())
  end)
  trk.list.frame:SetPoint("TOPLEFT", 0, -96)
  trk.list.frame:SetPoint("BOTTOMRIGHT", -26, 70)

  trk.status = Text(p, "GameFontHighlightSmall", 0.8, 0.8, 0.8)
  trk.status:SetPoint("BOTTOMLEFT", 6, 44)
  trk.status:SetPoint("RIGHT", -6, 0)
  trk.status:SetJustifyH("LEFT")

  local check = Button(p, "Check now", 110)
  check:SetPoint("BOTTOMLEFT", 2, 8)
  check:SetScript("OnClick", function() HW:CheckTracking("Check now button", true); HW:RefreshUI() end)

  local mm = MakeFrame("CheckButton", nil, p, { "UICheckButtonTemplate" })
  mm:SetSize(24, 24)
  mm:SetPoint("LEFT", check, "RIGHT", 20, 0)
  local mmText = Text(p, "GameFontHighlightSmall")
  mmText:SetPoint("LEFT", mm, "RIGHT", 0, 0)
  mmText:SetText("Show minimap button")
  mm:SetScript("OnClick", function(self)
    HandiworkDB.hideMinimap = not self:GetChecked()
    HW:UpdateMinimapButton()
  end)
  trk.mm = mm

  -- more options on the same row
  trk.opts = {}
  local prev = mmText
  for _, o in ipairs({
    { "skillBar", "Skill bar", function() HW:UpdateSkillBar() end },
    { "alerts", "Alerts", nil },
    { "learnAll", "Learn all at trainers", nil },
  }) do
    local cb = MakeFrame("CheckButton", nil, p, { "UICheckButtonTemplate" })
    cb:SetSize(24, 24)
    cb:SetPoint("LEFT", prev, "RIGHT", 14, 0)
    local t = Text(p, "GameFontHighlightSmall")
    t:SetPoint("LEFT", cb, "RIGHT", 0, 0)
    t:SetText(o[2])
    cb:SetScript("OnClick", function(self) HW:SetOpt(o[1], self:GetChecked() and true or false); if o[3] then o[3]() end end)
    trk.opts[o[1]] = cb
    prev = t
  end
  if DevVulxErrors and DevVulxErrors.ShareSwitch then
    trk.share = DevVulxErrors.ShareSwitch(p, "Handiwork", "Send errors to the author", "GameFontHighlightSmall")
    trk.share:SetPoint("TOPRIGHT", -170, -2)
  end
end

local function RefreshTracking()
  local s = HW.TrackingSettings()
  trk.auto:SetChecked(s.auto)
  trk.mm:SetChecked(not HandiworkDB.hideMinimap)
  for key, cb in pairs(trk.opts) do cb:SetChecked(HW:Opt(key, true)) end
  trk.colCat:SetShown(HW:IsDruid())
  local list = HW:TrackingList()
  trk.list:SetData(list)
  if #list == 0 then
    trk.status:SetText("This character has no tracking to pick yet. Learn Herbalism, Mining, or a class tracking first.")
  else
    local log = HandiworkDB.log
    local last = log[#log] or ""
    trk.status:SetText((last:gsub("^%S+%s+%S+%s+", "")))
  end
end

-- ---------------- Characters tab

local chars = {}
function BuildCharacters(p)
  local head = Text(p, "GameFontNormalLarge")
  head:SetPoint("TOPLEFT", 6, -4)
  head:SetText("Your characters")
  local sub = Text(p, "GameFontHighlightSmall", 0.8, 0.8, 0.8)
  sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
  sub:SetText("Log in each character once to add it. Open each profession window once so its recipes are read.")

  chars.list = List(p, 22, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 22, 0)
    r.name = Text(r); r.name:SetPoint("LEFT", 6, 0)
    r.bar = CreateFrame("StatusBar", nil, r)
    r.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    r.bar:SetStatusBarColor(0.75, 0.55, 0.2)
    r.bar:SetSize(150, 12)
    r.bar:SetPoint("LEFT", 200, 0)
    local bg = r.bar:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.5)
    r.barText = Text(r.bar, "GameFontHighlightSmall"); r.barText:SetPoint("CENTER")
    r.note = Text(r, "GameFontHighlightSmall", 0.75, 0.75, 0.75); r.note:SetPoint("LEFT", r.bar, "RIGHT", 10, 0)
  end, function(r, d)
    if d.header then
      r.icon:Hide(); r.bar:Hide(); r.note:SetText("")
      r.name:ClearAllPoints(); r.name:SetPoint("LEFT", 2, 0)
      r.name:SetFontObject("GameFontNormal")
      r.name:SetText(ClassColored(d.c.name, d.c.class) .. "  |cffaaaaaalevel " .. tostring(d.c.level or "?") .. "|r")
      if d.empty then r.note:SetText("") end
    else
      local pf = d.p
      r.icon:Show(); r.icon:SetTexture(pf.icon or 134400)
      r.name:ClearAllPoints(); r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
      r.name:SetFontObject("GameFontHighlight")
      r.name:SetText(pf.name or "?")
      r.bar:Show()
      r.bar:SetMinMaxValues(0, math.max(pf.max or 1, 1))
      r.bar:SetValue(pf.skill or 0)
      r.barText:SetText(("%d / %d"):format(pf.skill or 0, pf.max or 0))
      local nk, nm = 0, 0
      for _ in pairs(d.c.recipes[d.line] or {}) do nk = nk + 1 end
      for _ in pairs(d.c.missing[d.line] or {}) do nm = nm + 1 end
      local extra = ""
      local nr = HW.NextRank and HW:NextRank(pf, d.c.level)
      if nr and nr.ready then extra = "  |cffffd100train " .. nr.name .. "|r" end
      local tr = d.c.atTrainer and d.c.atTrainer[d.line]
      if tr and tr.n > 0 then extra = extra .. ("  |cff40ff40%d at trainer|r"):format(tr.n) end
      if d.c.recipes[d.line] then
        r.note:SetText(("%d known, %d to learn"):format(nk, nm) .. extra)
      elseif pf.kind == "primary" or pf.kind == "cooking" or pf.kind == "firstaid" then
        r.note:SetText("open its window once" .. extra)
      else
        r.note:SetText("")
      end
    end
  end)
  chars.list.frame:SetPoint("TOPLEFT", 0, -40)
  chars.list.frame:SetPoint("BOTTOMRIGHT", -26, 4)
end

local KIND_ORDER = { primary = 1, cooking = 2, firstaid = 3, fishing = 4 }
local function RefreshCharacters()
  local data = {}
  for _, c in ipairs(HW:Characters()) do
    data[#data + 1] = { header = true, c = c }
    local lines = {}
    for line, pf in pairs(c.profs or {}) do lines[#lines + 1] = { line = line, p = pf } end
    table.sort(lines, function(a, b)
      local ka, kb = KIND_ORDER[a.p.kind] or 9, KIND_ORDER[b.p.kind] or 9
      if ka ~= kb then return ka < kb end
      return (a.p.name or "") < (b.p.name or "")
    end)
    for _, l in ipairs(lines) do data[#data + 1] = { c = c, line = l.line, p = l.p } end
  end
  chars.list:SetData(data)
end

-- ---------------- Recipes tab

local rec = { who = nil, line = nil, show = "skillups", search = "" }
local SHOW = {
  { text = "Skill-ups first", value = "skillups" },
  { text = "Everything known", value = "known" },
  { text = "Not learned yet", value = "missing" },
}

local function RecChar()
  local chars_ = HandiworkDB.chars or {}
  return chars_[rec.who or UnitName("player")] or chars_[UnitName("player")]
end

function BuildRecipes(p)
  rec.whoDD = Dropdown(p, 150, function()
    local o = {}
    for _, c in ipairs(HW:Characters()) do o[#o + 1] = { text = ClassColored(c.name, c.class), value = c.name } end
    return o
  end, function() return rec.who or UnitName("player") end, function(v) rec.who = v; rec.line = nil; HW:RefreshUI() end, "Character")
  rec.whoDD:SetPoint("TOPLEFT", 2, -2)

  rec.lineDD = Dropdown(p, 150, function()
    local o, c = {}, RecChar()
    for line, pf in pairs(c and c.profs or {}) do
      if c.recipes[line] then o[#o + 1] = { text = pf.name, value = line } end
    end
    table.sort(o, function(a, b) return a.text < b.text end)
    return o
  end, function() return rec.line end, function(v) rec.line = v; HW:RefreshUI() end, "Profession")
  rec.lineDD:SetPoint("LEFT", rec.whoDD, "RIGHT", 8, 0)

  rec.showDD = Dropdown(p, 140, function() return SHOW end, function() return rec.show end,
    function(v) rec.show = v; HW:RefreshUI() end, "Show")
  rec.showDD:SetPoint("LEFT", rec.lineDD, "RIGHT", 8, 0)

  local sb = MakeFrame("EditBox", nil, p, { "SearchBoxTemplate", "InputBoxTemplate" })
  sb:SetSize(150, 20)
  sb:SetAutoFocus(false)
  sb:SetPoint("TOPLEFT", 8, -34)
  sb:HookScript("OnTextChanged", function(self) rec.search = (self:GetText() or ""):lower(); HW:RefreshUI() end)
  rec.searchBox = sb

  rec.info = Text(p, "GameFontHighlightSmall", 0.8, 0.8, 0.8)
  rec.info:SetPoint("LEFT", sb, "RIGHT", 12, 0)
  rec.info:SetPoint("RIGHT", p, "RIGHT", -6, 0)
  rec.info:SetJustifyH("LEFT")

  rec.list = List(p, 34, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(28, 28); r.icon:SetPoint("LEFT", 4, 0)
    r.name = Text(r); r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, -1); r.name:SetPoint("RIGHT", -80, 0)
    r.name:SetJustifyH("LEFT")
    r.line2 = Text(r, "GameFontHighlightSmall", 0.75, 0.75, 0.75)
    r.line2:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2); r.line2:SetPoint("RIGHT", -80, 0)
    r.line2:SetJustifyH("LEFT"); r.line2:SetWordWrap(false)
    r.right = Text(r, "GameFontHighlightSmall"); r.right:SetPoint("RIGHT", -6, 0)
    r:SetScript("OnEnter", function(self)
      local d = self.data; if not d then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if d.r.out then pcall(GameTooltip.SetItemByID, GameTooltip, d.r.out) else GameTooltip:AddLine(d.r.name or "?") end
      if d.r.reagents and #d.r.reagents > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Needs:", 1, 0.82, 0)
        local me = (rec.who or UnitName("player")) == UnitName("player")
        for _, rg in ipairs(d.r.reagents) do
          local have = me and HW:ItemCount(rg[1]) or nil
          local txt = ("%dx %s"):format(rg[2], HW:ItemName(rg[1]))
          if have then
            local ok = have >= rg[2]
            GameTooltip:AddDoubleLine(txt, ("have %d"):format(have), 1, 1, 1, ok and 0.3 or 1, ok and 1 or 0.3, 0.3)
          else
            GameTooltip:AddLine(txt, 1, 1, 1)
          end
        end
      end
      if d.missing and d.r.source then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(d.r.source, 1, 1, 1, true)
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    r.icon:SetTexture(d.r.icon or 134400)
    local col = d.missing and { 0.85, 0.85, 0.85 } or DIFF[d.diff] or DIFF[3]
    r.name:SetText(d.r.name or ("recipe " .. d.id))
    r.name:SetTextColor(col[1], col[2], col[3])
    if d.missing then
      local src = (d.r.source or "Where to get it: open the recipe in your profession window once."):gsub("|n", "  "):gsub("\n", "  ")
      local tr = HW.TrainerRecipe and HW:TrainerRecipe(d.r.name)
      if tr then src = ("|cff40ff40Trainer: skill %d, %s|r   "):format(tr.skill or 0, HW:Money(tr.cost)) .. src end
      r.line2:SetText(src)
      r.right:SetText("")
    else
      local parts = {}
      for _, rg in ipairs(d.r.reagents or {}) do parts[#parts + 1] = rg[2] .. " " .. HW:ItemName(rg[1]) end
      r.line2:SetText(table.concat(parts, ", "))
      if d.make then
        r.right:SetText(d.make > 0 and ("|cff40ff40make %d|r"):format(d.make) or "|cff888888make 0|r")
      else
        r.right:SetText("")
      end
    end
  end)
  rec.list.frame:SetPoint("TOPLEFT", 0, -60)
  rec.list.frame:SetPoint("BOTTOMRIGHT", -26, 4)
end

local function RefreshRecipes()
  local c = RecChar()
  if c then rec.who = c.name end
  -- pick a profession if none (or one this character doesn't have)
  if c and (not rec.line or not c.recipes[rec.line]) then
    rec.line = nil
    for line in pairs(c.recipes) do
      if c.profs[line] and c.profs[line].kind == "primary" then rec.line = line break end
    end
    if not rec.line then for line in pairs(c.recipes) do rec.line = line break end end
  end
  for _, dd in ipairs({ rec.whoDD, rec.lineDD, rec.showDD }) do pcall(dd.Refresh, dd) end

  local data = {}
  if not c or not rec.line then
    rec.info:SetText("Open a profession window on this character so Handiwork can read its recipes.")
    return rec.list:SetData(data)
  end
  local me = c.name == UnitName("player")
  local all = HandiworkDB.recipes
  local function match(r) return rec.search == "" or (r.name or ""):lower():find(rec.search, 1, true) end
  if rec.show == "missing" then
    for id in pairs(c.missing[rec.line] or {}) do
      local r = all[id]
      if r and match(r) then data[#data + 1] = { id = id, r = r, missing = true } end
    end
    table.sort(data, function(a, b) return (a.r.name or "") < (b.r.name or "") end)
  else
    for id, diff in pairs(c.recipes[rec.line] or {}) do
      local r = all[id]
      if r and match(r) then
        data[#data + 1] = { id = id, r = r, diff = diff, make = me and HW:CanMake(id) or nil }
      end
    end
    table.sort(data, function(a, b)
      if a.diff ~= b.diff then return a.diff < b.diff end
      return (a.r.name or "") < (b.r.name or "")
    end)
  end
  local pf = c.profs[rec.line]
  local when = pf and pf.scanned and date("%b %d", pf.scanned) or "?"
  rec.info:SetText(("%d shown. Read %s.%s"):format(#data, when,
    me and "" or "  (Make counts show on the character's own login.)"))
  rec.list:SetData(data)
end

-- ---------------- Cooldowns tab

local cds = {}
function BuildCooldowns(p)
  local head = Text(p, "GameFontNormalLarge")
  head:SetPoint("TOPLEFT", 6, -4)
  head:SetText("Cooldowns on every character")
  local sub = Text(p, "GameFontHighlightSmall", 0.8, 0.8, 0.8)
  sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
  sub:SetText("Transmutes and other recipe cooldowns, plus long spell cooldowns like Repair All and camp features.")

  cds.list = List(p, 26, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", 4, 0)
    r.name = Text(r); r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.who = Text(r, "GameFontHighlightSmall"); r.who:SetPoint("LEFT", 300, 0)
    r.left = Text(r); r.left:SetPoint("RIGHT", -8, 0)
    r.mail = Button(r, "Mail reagents", 110); r.mail:SetPoint("RIGHT", -80, 0)
    r.mail:SetScript("OnClick", function(self)
      local dd = self:GetParent().data
      HW:MailReagents(dd.c.name, dd.recipeID, 1)
    end)
  end, function(r, d)
    r.icon:SetTexture(d.cd.icon or 134400)
    r.name:SetText(d.cd.name or "?")
    r.who:SetText(ClassColored(d.c.name, d.c.class))
    r.left:SetText(TimeLeft(d.cd.readyAt - time()))
    r.mail:SetShown(d.recipeID and d.c.name ~= UnitName("player") and HW:MailboxOpen() and true or false)
  end)
  cds.list.frame:SetPoint("TOPLEFT", 0, -40)
  cds.list.frame:SetPoint("BOTTOMRIGHT", -26, 24)

  cds.empty = Text(p, "GameFontHighlight", 0.8, 0.8, 0.8)
  cds.empty:SetPoint("CENTER")
  cds.empty:SetText("Nothing on cooldown that Handiwork has seen yet.")

  local clear = Button(p, "Clear finished", 120)
  clear:SetPoint("BOTTOMLEFT", 2, 0)
  clear:SetScript("OnClick", function()
    local now = time()
    for _, c in pairs(HandiworkDB.chars or {}) do
      for k, v in pairs(c.cooldowns or {}) do if v.readyAt <= now then c.cooldowns[k] = nil end end
    end
    HW:RefreshUI()
  end)

  local t = 0
  p:SetScript("OnUpdate", function(_, e) t = t + e; if t > 15 then t = 0; HW:RefreshUI() end end)
end

local function RefreshCooldowns()
  local data = {}
  for _, c in ipairs(HW:Characters()) do
    for key, cd in pairs(c.cooldowns or {}) do
      data[#data + 1] = { c = c, cd = cd, recipeID = tonumber(tostring(key):match("^r(%d+)$")) }
    end
  end
  table.sort(data, function(a, b) return a.cd.readyAt < b.cd.readyAt end)
  cds.list:SetData(data)
  cds.empty:SetShown(#data == 0)
end

-- ---------------- refresh

local REFRESH = { RefreshTracking, RefreshCharacters, RefreshRecipes,
  function() HW.RefreshPlanner() end, function() HW.RefreshLeveling() end,
  function() HW.RefreshSmelting() end, function() HW.RefreshGathering() end, function() HW.RefreshSections() end, RefreshCooldowns }
function HW:RefreshUI()
  if not win or not win:IsShown() then return end
  local i = HandiworkDB.tab or 1
  local ok, err = pcall(REFRESH[i])
  if not ok then self:Log("ERROR drawing the " .. TAB_NAMES[i] .. " tab: " .. tostring(err)) end
end

local refreshing
HW.OnLogChanged = function()
  if refreshing or not win or not win:IsShown() or (HandiworkDB.tab or 1) ~= 1 then return end
  refreshing = true
  HW:RefreshUI()
  refreshing = nil
end

function HW:Toggle()
  if not win then
    local ok, err = pcall(BuildWindow)
    if not ok then
      self:Log("ERROR building the window: " .. tostring(err))
      self:Say("couldn't build its window. Open the debug log with the minimap button's right-click.")
      return
    end
  end
  win:SetShown(not win:IsShown())
end

-- ---------------- debug log window (select all + Ctrl+C to copy)

local dbgWin
function HW:ToggleDebug()
  if not dbgWin then
    dbgWin = MakeFrame("Frame", "HandiworkDebugFrame", UIParent, { "BasicFrameTemplateWithInset", "BackdropTemplate" })
    dbgWin:SetSize(600, 420)
    dbgWin:SetPoint("CENTER", 60, -40)
    dbgWin:SetFrameStrata("DIALOG")
    dbgWin:SetMovable(true); dbgWin:EnableMouse(true)
    dbgWin:RegisterForDrag("LeftButton")
    dbgWin:SetScript("OnDragStart", dbgWin.StartMoving)
    dbgWin:SetScript("OnDragStop", dbgWin.StopMovingOrSizing)
    tinsert(UISpecialFrames, "HandiworkDebugFrame")
    local t = dbgWin.TitleText or Text(dbgWin, "GameFontNormal")
    if not dbgWin.TitleText then t:SetPoint("TOP", 0, -6) end
    t:SetText("Handiwork debug log")

    local hint = Text(dbgWin, "GameFontHighlightSmall", 0.8, 0.8, 0.8)
    hint:SetPoint("TOPLEFT", 16, -30)
    hint:SetText("It's all selected: press Ctrl+C to copy.")

    local sf = MakeFrame("ScrollFrame", nil, dbgWin, { "UIPanelScrollFrameTemplate", "ScrollFrameTemplate" })
    sf:SetPoint("TOPLEFT", 14, -48)
    sf:SetPoint("BOTTOMRIGHT", -34, 44)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(540)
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

-- ---------------- minimap button (left-click: window, right-click: debug log)

local mmb
function HW:UpdateMinimapButton()
  if HandiworkDB.hideMinimap then if mmb then mmb:Hide() end return end
  if not mmb then
    mmb = CreateFrame("Button", "HandiworkMinimapButton", Minimap)
    mmb:SetSize(31, 31)
    mmb:SetFrameStrata("MEDIUM")
    mmb:SetFrameLevel(8)
    mmb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mmb:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = mmb:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 7, -5)
    icon:SetTexture("Interface\\Icons\\Trade_BlackSmithing")
    local border = mmb:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    -- Sit on the minimap's rim like the other buttons, whatever size the minimap is
    -- (WoW Forever's minimap is bigger than the old 140, so a fixed 80 landed inside the map).
    local function Place()
      local a = math.rad(HandiworkDB.minimapAngle or 200)
      local w = Minimap:GetWidth() or 0
      if w < 100 then w = 140 end
      local r = (w / 2) + 14
      mmb:ClearAllPoints()
      mmb:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    Place()
    Minimap:HookScript("OnSizeChanged", function() Place() end)
    C_Timer.After(1, Place)  -- the minimap can settle its size a moment after loading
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
    mmb:SetScript("OnClick", function(_, button)
      if button == "RightButton" then HW:ToggleDebug() else HW:Toggle() end
    end)
    mmb:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine("Handiwork")
      GameTooltip:AddLine("Click to open. Right-click for the debug log. Drag to move.", 1, 1, 1, true)
      GameTooltip:Show()
    end)
    mmb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  mmb:Show()
end

function Handiwork_OnCompartmentClick(_, button)
  if button == "RightButton" then HW:ToggleDebug() else HW:Toggle() end
end

HW:AfterLoad(function()
  HW:UpdateMinimapButton()
  SLASH_HANDIWORK1 = "/handiwork"
  SLASH_HANDIWORK2 = "/hw"
  SlashCmdList.HANDIWORK = function() HW:Toggle() end
end)
