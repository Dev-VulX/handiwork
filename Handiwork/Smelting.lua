-- Handiwork: the Smelting tab. Smelt or sell?
-- For every bar your miners can smelt, it compares what the ore sells for with what the bars
-- sell for (Auctionator's last scan, else vendor prices), counts the ore on all your characters
-- (with Stashwise), and says which way makes more, and whether smelting is still a skill-up.
-- Smelting recipes come from your miners' own profession window once they've opened it,
-- so WoW Forever's new ores show up too. Until then it uses the classic list below.

local _, HW = ...

-- Classic smelting, used until a miner's window has been read.
-- { bar, made, skill needed, { {reagent, count}, ... } }
local CLASSIC = {
  { 2840, 1, 1,   { { 2770, 1 } } },             -- Copper Bar: Copper Ore
  { 3576, 1, 65,  { { 2771, 1 } } },             -- Tin Bar: Tin Ore
  { 2841, 2, 65,  { { 2840, 1 }, { 3576, 1 } } }, -- Bronze Bar x2: Copper Bar + Tin Bar
  { 2842, 1, 75,  { { 2775, 1 } } },             -- Silver Bar: Silver Ore
  { 3575, 1, 125, { { 2772, 1 } } },             -- Iron Bar: Iron Ore
  { 3577, 1, 155, { { 2776, 1 } } },             -- Gold Bar: Gold Ore
  { 3859, 1, 165, { { 3575, 1 }, { 3857, 1 } } }, -- Steel Bar: Iron Bar + Coal
  { 3860, 1, 175, { { 3858, 1 } } },             -- Mithril Bar: Mithril Ore
  { 6037, 1, 230, { { 7911, 1 } } },             -- Truesilver Bar: Truesilver Ore
  { 11371, 1, 230, { { 11370, 8 } } },           -- Dark Iron Bar: 8 Dark Iron Ore (Black Forge)
  { 12359, 1, 250, { { 10620, 1 } } },           -- Thorium Bar: Thorium Ore
}

local function IsMining(name)
  name = (name or ""):lower()
  return name:find("mining", 1, true) or name:find("smelt", 1, true)
end

-- Everything that can be smelted: { out, made, reagents, knowers = { {c, diff} }, source }.
function HW:SmeltList()
  local byOut, any = {}, false
  -- 1. read from your miners' windows
  for _, c in ipairs(self:Characters()) do
    for line, pf in pairs(c.profs or {}) do
      if IsMining(pf.name) and c.recipes[line] then
        for id, diff in pairs(c.recipes[line]) do
          local r = HandiworkDB.recipes[id]
          if r and r.out and r.reagents and #r.reagents > 0 then
            any = true
            local e = byOut[r.out]
            if not e then
              e = { out = r.out, made = self:MadePer(r), reagents = r.reagents, knowers = {}, recipeID = id, source = "window" }
              byOut[r.out] = e
            end
            e.knowers[#e.knowers + 1] = { c = c, diff = diff }
          end
        end
      end
    end
  end
  -- 2. the classic list, for miners whose window hasn't been read yet
  for _, c in ipairs(self:Characters()) do
    for line, pf in pairs(c.profs or {}) do
      if IsMining(pf.name) and not c.recipes[line] then
        for _, s in ipairs(CLASSIC) do
          if (pf.skill or 0) >= s[3] then
            local e = byOut[s[1]]
            if not e then
              e = { out = s[1], made = s[2], reagents = s[4], knowers = {}, source = "list", skill = s[3] }
              byOut[s[1]] = e
            end
            local d = pf.skill - s[3]
            e.knowers[#e.knowers + 1] = { c = c, diff = d < 25 and 0 or d < 50 and 1 or d < 75 and 2 or 3, guess = true }
          end
        end
      end
    end
  end
  local out = {}
  for _, e in pairs(byOut) do
    table.sort(e.knowers, function(a, b) return a.diff < b.diff end)
    out[#out + 1] = e
  end
  return out, any
end

-- The money side of one smelt: per bar and for everything you hold.
function HW:SmeltMath(e)
  local inCost, complete = 0, true
  local crafts = math.huge
  for _, rg in ipairs(e.reagents) do
    local p = self:Price(rg[1])
    if p then inCost = inCost + p * rg[2] else complete = false end
    local have = self:Have(rg[1])
    crafts = math.min(crafts, math.floor(have / rg[2]))
  end
  if crafts == math.huge then crafts = 0 end
  local barPrice, src = self:Price(e.out)
  local outValue = barPrice and barPrice * e.made
  local gain = (outValue and complete) and (outValue - inCost) or nil
  return { inCost = complete and inCost or nil, outValue = outValue, gain = gain, crafts = crafts, src = src }
end

-- ---------- tab

local S = {}
function HW.BuildSmelting(p)
  local U = HW.ui
  local head = U.Text(p, "GameFontNormalLarge")
  head:SetPoint("TOPLEFT", 6, -4)
  head:SetText("Smelt or sell?")
  S.sub = U.Text(p, "GameFontHighlightSmall", 0.8, 0.8, 0.8)
  S.sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
  S.sub:SetPoint("RIGHT", p, "RIGHT", -6, 0)
  S.sub:SetJustifyH("LEFT")

  S.list = U.List(p, 44, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(32, 32); r.icon:SetPoint("LEFT", 4, 0)
    r.name = U.Text(r); r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, -1)
    r.from = U.Text(r, "GameFontHighlightSmall", 0.75, 0.75, 0.75); r.from:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.from:SetPoint("RIGHT", -230, 0); r.from:SetJustifyH("LEFT"); r.from:SetWordWrap(false)
    r.who = U.Text(r, "GameFontHighlightSmall"); r.who:SetPoint("TOPLEFT", r.from, "BOTTOMLEFT", 0, -2)
    r.who:SetPoint("RIGHT", -230, 0); r.who:SetJustifyH("LEFT"); r.who:SetWordWrap(false)
    r.verdict = U.Text(r, "GameFontNormal"); r.verdict:SetPoint("TOPRIGHT", -6, -4); r.verdict:SetJustifyH("RIGHT")
    r.detail = U.Text(r, "GameFontHighlightSmall", 0.85, 0.85, 0.85); r.detail:SetPoint("TOPRIGHT", r.verdict, "BOTTOMRIGHT", 0, -3)
    r.detail:SetJustifyH("RIGHT")
    r:SetScript("OnEnter", function(self)
      local e, m = self.data.e, self.data.m
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      pcall(GameTooltip.SetItemByID, GameTooltip, e.out)
      GameTooltip:AddLine(" ")
      for _, rg in ipairs(e.reagents) do
        GameTooltip:AddLine(("Smelted from %dx %s"):format(rg[2], HW:ItemName(rg[1])), 1, 0.82, 0)
        HW:AddHolderLines(GameTooltip, rg[1])
      end
      GameTooltip:AddLine(" ")
      GameTooltip:AddDoubleLine("Selling what goes in", HW:Money(m.inCost), 1, 0.82, 0, 1, 1, 1)
      GameTooltip:AddDoubleLine(("Selling the %s"):format(e.made > 1 and (e.made .. " bars") or "bar"), HW:Money(m.outValue), 1, 0.82, 0, 1, 1, 1)
      if m.src == "vendor" then GameTooltip:AddLine("No auction price: using vendor prices.", 0.6, 0.6, 0.6, true) end
      if e.source == "list" then
        GameTooltip:AddLine("From the classic list. Open your Mining window once on a miner for WoW Forever's own list.", 0.6, 0.6, 0.6, true)
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    local e, m = d.e, d.m
    r.icon:SetTexture(HW:ItemIcon(e.out))
    r.name:SetText(HW:ItemName(e.out) .. (e.made > 1 and (" x" .. e.made) or ""))
    local parts = {}
    for _, rg in ipairs(e.reagents) do parts[#parts + 1] = rg[2] .. " " .. HW:ItemName(rg[1]) end
    r.from:SetText("from " .. table.concat(parts, " + ") .. ("   |cffffffffyou can smelt %d|r"):format(m.crafts))
    local who = {}
    for i, k in ipairs(e.knowers) do
      if i > 3 then break end
      local col = HW.ui.DIFF[k.diff] or HW.ui.DIFF[3]
      local tag = k.diff <= 1 and (" |cff%02x%02x%02xskill-up|r"):format(math.floor(col[1] * 255), math.floor(col[2] * 255), math.floor(col[3] * 255)) or ""
      who[#who + 1] = HW.ClassColored(k.c.name, k.c.class) .. tag
    end
    r.who:SetText(table.concat(who, ", "))
    if not m.gain then
      r.verdict:SetText("|cff999999No prices yet|r")
      r.detail:SetText(HW:HasAuctionator() and "Scan the auction house in Auctionator" or "Install Auctionator for prices")
    elseif m.gain > 0 then
      r.verdict:SetText("|cff40ff40Smelt it|r")
      r.detail:SetText("+" .. HW:Money(m.gain) .. " each" .. (m.crafts > 0 and ("   +" .. HW:Money(m.gain * m.crafts) .. " for all") or ""))
    elseif m.gain < 0 then
      local skillup = e.knowers[1] and e.knowers[1].diff <= 1
      r.verdict:SetText(skillup and "|cffffd100Sell it (or smelt for skill)|r" or "|cffff6060Sell the ore|r")
      r.detail:SetText(HW:Money(-m.gain) .. " more each as ore")
    else
      r.verdict:SetText("|cffffffffEither way|r")
      r.detail:SetText("same price")
    end
  end)
  S.list.frame:SetPoint("TOPLEFT", 0, -44)
  S.list.frame:SetPoint("BOTTOMRIGHT", -26, 4)

  S.empty = U.Text(p, "GameFontHighlight", 0.8, 0.8, 0.8)
  S.empty:SetPoint("CENTER")
  S.empty:SetWidth(420)
  S.empty:SetText("None of your characters has Mining yet. Log in each miner once so Handiwork sees it.")
end

function HW.RefreshSmelting()
  if not S.list then return end
  local list, fromWindow = HW:SmeltList()
  local data = {}
  for _, e in ipairs(list) do data[#data + 1] = { e = e, m = HW:SmeltMath(e) } end
  table.sort(data, function(a, b)
    if (a.m.crafts > 0) ~= (b.m.crafts > 0) then return a.m.crafts > 0 end   -- what you hold first
    local ga, gb = a.m.gain and math.abs(a.m.gain * math.max(a.m.crafts, 1)) or -1, b.m.gain and math.abs(b.m.gain * math.max(b.m.crafts, 1)) or -1
    if ga ~= gb then return ga > gb end
    return HW:ItemName(a.e.out) < HW:ItemName(b.e.out)
  end)
  S.list:SetData(data)
  S.empty:SetShown(#data == 0)
  local bits = {}
  bits[#bits + 1] = HW:HasAuctionator() and "Auctionator prices" or "vendor prices (install Auctionator for auction prices)"
  bits[#bits + 1] = HW:HasStashwise() and "ore on all your characters" or "ore on this character (Stashwise counts all)"
  if not fromWindow and #data > 0 then bits[#bits + 1] = "open Mining on a miner for Forever's full list" end
  S.sub:SetText("Using " .. table.concat(bits, ", ") .. ".")
end
