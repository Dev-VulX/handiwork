-- Handiwork: gathering.
--   Tooltips:  herb and ore nodes show the skill they need, colored against your skill
--              (red = can't, then orange, yellow, green, gray like recipes). Beasts, alive or dead,
--              show the Skinning they need. Works on the world and on minimap blips.
--   Session:   nodes gathered, per hour, what came out of them and what it's worth, gold per hour.
--   Zones:     remembers what you've gathered in each zone, so the tab can say what's here.
--   Needs:     the gathered items your crafting queue still needs, and where you've found them.

local _, HW = ...

-- Classic node skills. WoW Forever's new nodes show up as "not known yet".
local NODES = {
  -- herbs
  ["peacebloom"] = 1, ["silverleaf"] = 1, ["earthroot"] = 15, ["mageroyal"] = 50, ["briarthorn"] = 70,
  ["stranglekelp"] = 85, ["bruiseweed"] = 100, ["wild steelbloom"] = 115, ["grave moss"] = 120,
  ["kingsblood"] = 125, ["liferoot"] = 150, ["fadeleaf"] = 160, ["goldthorn"] = 170,
  ["khadgar's whisker"] = 185, ["wintersbite"] = 195, ["firebloom"] = 205, ["purple lotus"] = 210,
  ["arthas' tears"] = 220, ["sungrass"] = 230, ["blindweed"] = 235, ["ghost mushroom"] = 245,
  ["gromsblood"] = 250, ["golden sansam"] = 260, ["dreamfoil"] = 270, ["mountain silversage"] = 280,
  ["plaguebloom"] = 285, ["icecap"] = 290, ["black lotus"] = 300,
  -- ore
  ["copper vein"] = 1, ["tin vein"] = 65, ["incendicite mineral vein"] = 65, ["silver vein"] = 75,
  ["lesser bloodstone deposit"] = 75, ["iron deposit"] = 125, ["indurium mineral vein"] = 150,
  ["gold vein"] = 155, ["mithril deposit"] = 175, ["truesilver deposit"] = 230, ["dark iron deposit"] = 230,
  ["small thorium vein"] = 245, ["rich thorium vein"] = 275,
  ["ooze covered silver vein"] = 75, ["ooze covered gold vein"] = 155, ["ooze covered mithril deposit"] = 175,
  ["ooze covered truesilver deposit"] = 230, ["ooze covered thorium vein"] = 245, ["ooze covered rich thorium vein"] = 275,
}
local ORE_WORDS = { "vein", "deposit", "lode" }

local function NodeKind(name)
  local n = name:lower()
  for _, w in ipairs(ORE_WORDS) do if n:find(w, 1, true) then return "mining" end end
  return "herbalism"
end

-- Your skill in a gathering profession, or nil.
function HW:GatherSkill(kind)
  local me = HandiworkDB.chars and HandiworkDB.chars[UnitName("player")]
  for _, pf in pairs(me and me.profs or {}) do
    local n = (pf.name or ""):lower()
    if n:find(kind, 1, true) then return pf.skill or 0, pf.name end
  end
end

-- Color for "need" against "have": red, orange, yellow, green, gray.
local function SkillColor(need, have)
  if not have then return 0.8, 0.8, 0.8 end
  local d = have - need
  if d < 0 then return 1, 0.25, 0.25 end
  if d < 25 then return 1, 0.5, 0.25 end
  if d < 50 then return 1, 1, 0 end
  if d < 100 then return 0.25, 0.75, 0.25 end
  return 0.55, 0.55, 0.55
end

-- Skinning needed for a beast of this level.
function HW:SkinningFor(level)
  if not level or level < 1 then return nil end
  if level <= 10 then return 1 end
  if level <= 20 then return (level - 10) * 10 end
  return level * 5
end

-- 0.7.1: the skill where a beast turns yellow, green and gray. Same steps as SkillColor above.
-- Colors you've already passed are left out. nil when you can't skin it yet or it's gray.
local TURNS = { { 25, "ffff00", "Yellow" }, { 50, "40bf40", "Green" }, { 100, "8c8c8c", "Gray" } }
function HW:SkinTurns(need, have)
  if not need or not have or have < need then return nil end
  local out = {}
  for _, t in ipairs(TURNS) do
    if have < need + t[1] then out[#out + 1] = ("|cff%s%s at %d|r"):format(t[2], t[3], need + t[1]) end
  end
  if #out == 0 then return nil end
  return table.concat(out, ", ")
end

local lastNode = { name = nil, at = 0 }

local function AddNodeLine(tt, name)
  if issecretvalue and issecretvalue(name) then return end
  if type(name) ~= "string" or name == "" then return end
  local key = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
  local need = NODES[key]
  local kind = NodeKind(key)
  local have, profName = HW:GatherSkill(kind)
  if not need and not (key:find("vein") or key:find("deposit") or key:find("lode")) then return end
  lastNode.name, lastNode.at = name, GetTime()
  if tt._hwDone == name then return end
  tt._hwDone = name
  local r, g, b = SkillColor(need or 0, have)
  local label = kind == "mining" and "Mining" or "Herbalism"
  if need then
    tt:AddLine(("%s %d%s"):format(label, need, have and ("  (you: " .. have .. ")") or ""), r, g, b)
  else
    tt:AddLine(label .. ": skill not known yet" .. (have and ("  (you: " .. have .. ")") or ""), 0.7, 0.7, 0.7)
  end
  tt:Show()
end

-- 0.5.4: in Forever 1.60.1 the unit a tooltip hands back can be a secret value, and so can
-- the answers about it; any secret means we just leave the skinning line off.
local function Secret(v) return issecretvalue and issecretvalue(v) end
-- 0.7.1: beasts you can't skin. Only used on live ones, to keep the line off them.
local NO_SKIN = { Spider = true, Crab = true, Scorpid = true, Owl = true, ["Carrion Bird"] = true }
local function AddSkinLine(tt, unit)
  if Secret(unit) then unit = "mouseover" end
  if not unit then return end
  local ok, exists, dead, ctype, level = pcall(function()
    return UnitExists(unit), UnitIsDead(unit), UnitCreatureType and UnitCreatureType(unit), UnitLevel(unit)
  end)
  if not ok or Secret(exists) or Secret(dead) or Secret(ctype) or Secret(level) then return end
  if not exists then return end
  if ctype ~= "Beast" and ctype ~= "Dragonkin" then return end
  local need = HW:SkinningFor(level)
  if not need then return end
  local have = HW:GatherSkill("skinning")
  if not dead then   -- alive: only for skinners, and never on somebody's pet
    if not have then return end
    local ok2, owned, family = pcall(function()
      return UnitPlayerControlled and UnitPlayerControlled(unit), UnitCreatureFamily and UnitCreatureFamily(unit)
    end)
    if not ok2 or Secret(owned) or Secret(family) or owned or (family and NO_SKIN[family]) then return end
  end
  local r, g, b = SkillColor(need, have)
  tt:AddLine(("Skinning %d%s"):format(need, have and ("  (you: " .. have .. ")") or ""), r, g, b)
  local turns = HW:SkinTurns(need, have)
  if turns then tt:AddLine(turns, 0.8, 0.8, 0.8) end
  tt:Show()
end

-- Minimap blips can list several things, one per line.
local function ScanTooltipLines(tt)
  local name = tt:GetName()
  if not name then return end
  for i = 1, math.min(tt:NumLines() or 0, 6) do
    local fs = _G[name .. "TextLeft" .. i]
    local text = fs and fs:GetText()
    -- 0.5.3: minimap tooltips can be secret in Forever (a player's name, say); skip those lines
    if issecretvalue and issecretvalue(text) then text = nil end
    if type(text) == "string" then
      for part in text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gmatch("[^\n]+") do
        if NODES[part:lower()] then AddNodeLine(tt, part) return end
      end
    end
  end
end

local function HookTooltips()
  if not HW:Opt("nodeTips", true) then return end
  GameTooltip:HookScript("OnTooltipCleared", function(tt) tt._hwDone = nil end)
  local T = Enum and Enum.TooltipDataType
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and T then
    TooltipDataProcessor.AddTooltipPostCall(T.Object, function(tt, data)
      if tt ~= GameTooltip or not HW:Opt("nodeTips", true) then return end
      local line = data and data.lines and data.lines[1]
      AddNodeLine(tt, line and line.leftText)
    end)
    if T.MinimapMouseover then
      TooltipDataProcessor.AddTooltipPostCall(T.MinimapMouseover, function(tt)
        if tt == GameTooltip and HW:Opt("nodeTips", true) then ScanTooltipLines(tt) end
      end)
    end
    TooltipDataProcessor.AddTooltipPostCall(T.Unit, function(tt)
      if tt ~= GameTooltip or not HW:Opt("nodeTips", true) then return end
      local _, unit = tt:GetUnit()
      AddSkinLine(tt, unit or "mouseover")
    end)
    HW:Log("Node tooltips: hooked through TooltipDataProcessor.")
  else
    GameTooltip:HookScript("OnShow", function(tt)
      if not HW:Opt("nodeTips", true) then return end
      local _, unit = tt:GetUnit()
      if unit then AddSkinLine(tt, unit) else ScanTooltipLines(tt) end
    end)
    HW:Log("Node tooltips: hooked GameTooltip OnShow (no TooltipDataProcessor).")
  end
end

-- ---------- session and zones

local S = { start = time(), nodes = 0, items = {}, kinds = {}, value = 0 }
HW.gatherSession = S
local GATHER_SPELLS = { ["herb gathering"] = "herbalism", ["mining"] = "mining", ["skinning"] = "skinning", ["fishing"] = "fishing" }
local lastGather = { kind = nil, at = -100, node = nil }

local function Zone() return (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "?" end

local function SpellName(id)
  if C_Spell and C_Spell.GetSpellName then local ok, n = pcall(C_Spell.GetSpellName, id) if ok then return n end end
  if GetSpellInfo then return (GetSpellInfo(id)) end
end

HW:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
  if unit ~= "player" or not spellID then return end
  local kind = GATHER_SPELLS[(SpellName(spellID) or ""):lower()]
  if not kind then return end
  lastGather.kind, lastGather.at = kind, GetTime()
  lastGather.node = (GetTime() - lastNode.at < 15) and lastNode.name or nil
  S.nodes = S.nodes + 1
  S.kinds[kind] = (S.kinds[kind] or 0) + 1
  if lastGather.node then
    HandiworkDB.zones = HandiworkDB.zones or {}
    local z = HandiworkDB.zones[Zone()] or { nodes = {}, items = {} }
    HandiworkDB.zones[Zone()] = z
    z.nodes[lastGather.node] = (z.nodes[lastGather.node] or 0) + 1
  end
  HW:Log(("Gathered (%s)%s in %s."):format(kind, lastGather.node and (": " .. lastGather.node) or "", Zone()))
end)

-- What came out of the node: read the loot window right after a gather.
HW:On("LOOT_READY", function()
  if GetTime() - lastGather.at > 6 then return end
  if not (GetNumLootItems and GetLootSlotLink) then return end
  HandiworkDB.zones = HandiworkDB.zones or {}
  local z = HandiworkDB.zones[Zone()] or { nodes = {}, items = {} }
  HandiworkDB.zones[Zone()] = z
  for i = 1, GetNumLootItems() do
    local link = GetLootSlotLink(i)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then
      local _, _, qty = GetLootSlotInfo(i)
      qty = tonumber(qty) or 1
      S.items[id] = (S.items[id] or 0) + qty
      z.items[id] = (z.items[id] or 0) + qty
      S.value = S.value + (HW:Price(id) or 0) * qty
    end
  end
  lastGather.at = -100   -- one loot per gather
  HW:RefreshUI()
end)

-- ---------- tab

local G = {}
function HW.BuildGathering(p)
  local U = HW.ui
  local head = U.Text(p, "GameFontNormalLarge")
  head:SetPoint("TOPLEFT", 6, -4)
  head:SetText("This session")
  G.stats = U.Text(p, "GameFontHighlight")
  G.stats:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
  G.stats:SetPoint("RIGHT", p, "CENTER", -10, 0)
  G.stats:SetJustifyH("LEFT")

  G.items = U.List(p, 20, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 2, 0)
    r.name = U.Text(r, "GameFontHighlightSmall"); r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0); r.name:SetPoint("RIGHT", -110, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.nums = U.Text(r, "GameFontHighlightSmall"); r.nums:SetPoint("RIGHT", -2, 0)
    r:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetItemByID, GameTooltip, self.data.id); GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    r.icon:SetTexture(HW:ItemIcon(d.id))
    r.name:SetText(HW:ItemName(d.id))
    r.nums:SetText(("%d   %s"):format(d.n, d.value and HW:Money(d.value) or ""))
  end)
  G.items.frame:SetPoint("TOPLEFT", 0, -70)
  G.items.frame:SetPoint("BOTTOMRIGHT", p, "BOTTOM", -30, 34)

  local reset = U.Button(p, "New session", 110)
  reset:SetPoint("BOTTOMLEFT", 2, 4)
  reset:SetScript("OnClick", function()
    S.start, S.nodes, S.value = time(), 0, 0
    wipe(S.items); wipe(S.kinds)
    HW:Log("Gathering session reset."); HW:RefreshUI()
  end)

  local tips = U.MakeFrame("CheckButton", nil, p, { "UICheckButtonTemplate" })
  tips:SetSize(24, 24); tips:SetPoint("LEFT", reset, "RIGHT", 10, 0)
  local tt = U.Text(p, "GameFontHighlightSmall"); tt:SetPoint("LEFT", tips, "RIGHT", 0, 0)
  tt:SetText("Skill on node and beast tooltips")
  tips:SetScript("OnClick", function(self) HW:SetOpt("nodeTips", self:GetChecked() and true or false) end)
  G.tips = tips

  -- right: this zone, and what the queue needs
  local zh = U.Text(p, "GameFontNormal")
  zh:SetPoint("TOPLEFT", p, "TOP", 0, -6)
  G.zoneHead = zh
  G.zone = U.Text(p, "GameFontHighlightSmall", 0.85, 0.85, 0.85)
  G.zone:SetPoint("TOPLEFT", zh, "BOTTOMLEFT", 0, -4)
  G.zone:SetPoint("RIGHT", p, "RIGHT", -6, 0)
  G.zone:SetJustifyH("LEFT")
  G.zone:SetHeight(70); G.zone:SetJustifyV("TOP")

  local nh = U.Text(p, "GameFontNormal")
  nh:SetPoint("TOPLEFT", p, "TOP", 0, -100)
  nh:SetText("Your queue still needs")
  G.needs = U.List(p, 30, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(20, 20); r.icon:SetPoint("LEFT", 2, 0)
    r.name = U.Text(r, "GameFontHighlightSmall"); r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 2); r.name:SetPoint("RIGHT", -70, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.where = U.Text(r, "GameFontHighlightSmall", 0.65, 0.65, 0.65); r.where:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1)
    r.where:SetPoint("RIGHT", -70, 0); r.where:SetJustifyH("LEFT"); r.where:SetWordWrap(false)
    r.nums = U.Text(r, "GameFontHighlightSmall"); r.nums:SetPoint("RIGHT", -2, 0)
    r:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetItemByID, GameTooltip, self.data.id)
      GameTooltip:AddLine(" "); HW:AddHolderLines(GameTooltip, self.data.id); GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    r.icon:SetTexture(HW:ItemIcon(d.id))
    r.name:SetText(HW:ItemName(d.id) .. (d.here and "  |cff40ff40found here|r" or ""))
    r.where:SetText(#d.zones > 0 and ("found in " .. table.concat(d.zones, ", ")) or "not gathered anywhere yet")
    r.nums:SetText(("|cffff6060get %d|r"):format(d.buy))
  end)
  G.needs.frame:SetPoint("TOPLEFT", nh, "BOTTOMLEFT", 0, -4)
  G.needs.frame:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -24, 34)
  G.needsEmpty = U.Text(p, "GameFontHighlightSmall", 0.7, 0.7, 0.7)
  G.needsEmpty:SetPoint("TOPLEFT", nh, "BOTTOMLEFT", 0, -8)
  G.needsEmpty:SetText("Nothing gatherable is short. Add crafts in the Planner or Leveling tabs.")

  local t = 0
  p:SetScript("OnUpdate", function(_, e) t = t + e; if t > 10 then t = 0; HW:RefreshUI() end end)
end

function HW.RefreshGathering()
  if not G.items then return end
  G.tips:SetChecked(HW:Opt("nodeTips", true))
  local hours = math.max((time() - S.start) / 3600, 1 / 60)
  local kinds = {}
  for k, n in pairs(S.kinds) do kinds[#kinds + 1] = n .. " " .. k end
  G.stats:SetText(("%d nodes  (%.0f an hour)%s\nWorth about %s  (%s an hour)"):format(S.nodes, S.nodes / hours,
    #kinds > 0 and ("\n" .. table.concat(kinds, ", ")) or "", HW:Money(S.value), HW:Money(S.value / hours)))
  local items = {}
  for id, n in pairs(S.items) do
    local p = HW:Price(id)
    items[#items + 1] = { id = id, n = n, value = p and p * n }
  end
  table.sort(items, function(a, b) return (a.value or 0) > (b.value or 0) end)
  G.items:SetData(items)

  -- this zone
  local zname = Zone()
  G.zoneHead:SetText("In " .. zname)
  local z = HandiworkDB.zones and HandiworkDB.zones[zname]
  local parts = {}
  if z then
    local nodes = {}
    for name, n in pairs(z.nodes or {}) do nodes[#nodes + 1] = { name = name, n = n } end
    table.sort(nodes, function(a, b) return a.n > b.n end)
    for i, nd in ipairs(nodes) do
      if i > 8 then break end
      local need = NODES[nd.name:lower()]
      local have = HW:GatherSkill(NodeKind(nd.name))
      local r, g, b = SkillColor(need or 0, have)
      parts[#parts + 1] = ("|cff%02x%02x%02x%s|r x%d"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), nd.name, nd.n)
    end
  end
  G.zone:SetText(#parts > 0 and ("You've gathered: " .. table.concat(parts, ", "))
    or "Nothing gathered here yet. Handiwork remembers what you gather in each zone.")

  -- what the queue needs that you gather
  local needs = {}
  for _, s in ipairs(HW:ShoppingList()) do
    if s.buy > 0 and HW:IsFarmable(s.id) then
      local zones, here = {}, false
      for zn, zz in pairs(HandiworkDB.zones or {}) do
        if zz.items and zz.items[s.id] then
          zones[#zones + 1] = zn
          if zn == zname then here = true end
        end
      end
      table.sort(zones)
      needs[#needs + 1] = { id = s.id, buy = s.buy, zones = zones, here = here }
    end
  end
  table.sort(needs, function(a, b) if a.here ~= b.here then return a.here end return a.buy > b.buy end)
  G.needs:SetData(needs)
  G.needsEmpty:SetShown(#needs == 0)
end

HW:AfterLoad(function() HW:Safe("tooltips", HookTooltips) end)

function HW:GatherReport()
  local nz = 0
  for _ in pairs(HandiworkDB.zones or {}) do nz = nz + 1 end
  return ("Gathering: %d nodes this session, %d zones remembered. Node tips %s, TooltipDataProcessor %s.")
    :format(S.nodes, nz, tostring(self:Opt("nodeTips", true)), TooltipDataProcessor and "yes" or "no")
end
