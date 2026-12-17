-- Handiwork: disenchanting.
--   What an uncommon (green), rare (blue) or epic (purple) weapon or armor piece disenchants into,
--   from the classic tables by item level, what that's worth, and whether to disenchant or sell.
--   Shown on item tooltips (when one of your characters has Enchanting) and in the
--   Professions tab's Enchanting section, which lists everything in your bags with a
--   Disenchant button.

local _, HW = ...

local DUST = { strange = 10940, soul = 11083, vision = 11137, dream = 11176, illusion = 16204 }
local ESS = {
  lmagic = 10938, gmagic = 10939, lastral = 10998, gastral = 11082, lmystic = 11134, gmystic = 11135,
  lnether = 11174, gnether = 11175, leternal = 16202, geternal = 16203,
}
local SHARD = {
  sglim = 10978, lglim = 11084, sglow = 11138, lglow = 11139, srad = 11177, lrad = 11178,
  sbril = 14343, lbril = 14344, nexus = 20725,
}

-- Uncommon items by item level: { max ilvl, dust, dust min, dust max, essence, ess min, ess max, shard, enchanting needed }
local GREEN = {
  { 15, DUST.strange, 1, 2, ESS.lmagic, 1, 2, nil, 1 },
  { 20, DUST.strange, 2, 3, ESS.gmagic, 1, 2, SHARD.sglim, 1 },
  { 25, DUST.strange, 4, 6, ESS.lastral, 1, 2, SHARD.sglim, 25 },
  { 30, DUST.soul, 1, 2, ESS.gastral, 1, 2, SHARD.lglim, 50 },
  { 35, DUST.soul, 2, 5, ESS.lmystic, 1, 2, SHARD.sglow, 75 },
  { 40, DUST.vision, 1, 2, ESS.gmystic, 1, 2, SHARD.lglow, 100 },
  { 45, DUST.vision, 2, 5, ESS.lnether, 1, 2, SHARD.srad, 125 },
  { 50, DUST.dream, 1, 2, ESS.gnether, 1, 2, SHARD.lrad, 150 },
  { 55, DUST.dream, 2, 5, ESS.leternal, 1, 2, SHARD.sbril, 175 },
  { 60, DUST.illusion, 1, 2, ESS.geternal, 1, 2, SHARD.lbril, 200 },
  { 65, DUST.illusion, 2, 5, ESS.geternal, 2, 3, SHARD.lbril, 225 },
}
-- Rare items: { max ilvl, shard, enchanting needed }
local BLUE = {
  { 25, SHARD.sglim, 25 }, { 30, SHARD.lglim, 50 }, { 35, SHARD.sglow, 75 }, { 40, SHARD.lglow, 100 },
  { 45, SHARD.srad, 125 }, { 50, SHARD.lrad, 150 }, { 55, SHARD.sbril, 175 }, { 99, SHARD.lbril, 200 },
}

-- What an item disenchants into. Returns { skill, out = { {id, chance, min, max} } } or nil.
function HW:Disenchant(itemID)
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not get then return nil end
  local ok, name, _, quality, ilvl, _, _, _, _, equipLoc, _, _, classID = pcall(get, itemID)
  if not ok or not name then return nil end
  if classID ~= 2 and classID ~= 4 then return nil end
  if equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD" or equipLoc == "" or not equipLoc then return nil end
  ilvl = ilvl or 0
  local weapon = classID == 2
  if quality == 2 then
    for _, t in ipairs(GREEN) do
      if ilvl <= t[1] then
        local dust, ess = weapon and 0.2 or 0.75, weapon and 0.75 or 0.2
        local out = { { t[2], dust, t[3], t[4] }, { t[5], ess, t[6], t[7] } }
        if t[8] then out[#out + 1] = { t[8], 0.05, 1, 1 } end
        return { skill = t[9], out = out }
      end
    end
  elseif quality == 3 then
    for _, t in ipairs(BLUE) do
      if ilvl <= t[1] then
        local out = { { t[2], ilvl > 55 and 0.995 or 1, 1, 1 } }
        if ilvl > 55 then out[2] = { SHARD.nexus, 0.005, 1, 1 } end
        return { skill = t[3], out = out }
      end
    end
  elseif quality == 4 then
    if ilvl <= 45 then return { skill = 125, out = { { SHARD.srad, 1, 2, 4 } } } end
    if ilvl <= 50 then return { skill = 150, out = { { SHARD.lrad, 1, 2, 4 } } } end
    if ilvl <= 55 then return { skill = 175, out = { { SHARD.sbril, 1, 2, 4 } } } end
    return { skill = 225, out = { { SHARD.nexus, 1, 1, 2 } } }
  end
end

-- Average value of disenchanting one item (nil if no prices).
function HW:DisenchantValue(de)
  if not de then return nil end
  local v, any = 0, false
  for _, o in ipairs(de.out) do
    local p = self:Price(o[1])
    if p then any = true; v = v + p * o[2] * (o[3] + o[4]) / 2 end
  end
  return any and v or nil
end

-- Your best Enchanting skill: on this character, and on any character.
function HW:EnchantingSkill()
  local mine, best, bestName
  for _, c in ipairs(self:Characters()) do
    for _, pf in pairs(c.profs or {}) do
      if (pf.name or ""):lower():find("enchanting", 1, true) then
        if c.name == UnitName("player") then mine = pf.skill end
        if not best or (pf.skill or 0) > best then best, bestName = pf.skill or 0, c.name end
      end
    end
  end
  return mine, best, bestName
end

local function AddDELines(tt, itemID)
  if not itemID or not HW:Opt("deTips", true) then return end
  local _, best, bestName = HW:EnchantingSkill()
  if not best then return end
  local de = HW:Disenchant(itemID)
  if not de then return end
  local parts = {}
  for _, o in ipairs(de.out) do
    if o[2] >= 0.05 then
      parts[#parts + 1] = ("%s %s"):format(o[3] == o[4] and o[3] or (o[3] .. "-" .. o[4]), HW:ItemName(o[1]))
    end
  end
  tt:AddLine("Disenchants into: " .. table.concat(parts, ", "), 0.75, 0.55, 1, true)
  local v = HW:DisenchantValue(de)
  local can = best >= de.skill
  tt:AddDoubleLine(("Worth about %s"):format(HW:Money(v)),
    can and ("|cff40ff40%s can (needs %d)|r"):format(bestName, de.skill) or ("|cffff6060needs Enchanting %d|r"):format(de.skill),
    0.75, 0.55, 1, 1, 1, 1)
end

HW:AfterLoad(function()
  local T = Enum and Enum.TooltipDataType
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and T and T.Item then
    TooltipDataProcessor.AddTooltipPostCall(T.Item, function(tt, data)
      if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
      HW:Safe("disenchant tooltip", AddDELines, tt, data and data.id)
    end)
  elseif GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetItem", function(tt)
      local _, link = tt:GetItem()
      local id = link and tonumber(link:match("item:(%d+)"))
      HW:Safe("disenchant tooltip", AddDELines, tt, id)
    end)
  end
end)

-- Everything in your bags that can be disenchanted: { bag, slot, id, link, de, value, vendor, ah, bound }
function HW:DisenchantableInBags()
  local out = {}
  local C = C_Container
  if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return out end
  for bag = 0, 4 do
    for slot = 1, C.GetContainerNumSlots(bag) or 0 do
      local info = C.GetContainerItemInfo(bag, slot)
      if info and info.itemID and (info.quality or 0) >= 2 then
        local de = self:Disenchant(info.itemID)
        if de then
          out[#out + 1] = { bag = bag, slot = slot, id = info.itemID, link = info.hyperlink, icon = info.iconFileID,
            de = de, value = self:DisenchantValue(de), vendor = self.VendorSellPrice(info.itemID),
            ah = (not info.isBound) and self:AHPrice(info.itemID) or nil, bound = info.isBound }
        end
      end
    end
  end
  table.sort(out, function(a, b) return (a.value or 0) > (b.value or 0) end)
  return out
end
