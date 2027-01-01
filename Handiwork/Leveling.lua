-- Handiwork: the Leveling tab. The cheapest way from your skill now to the next goal.
-- For each point it picks the recipe with the lowest cost per expected skill point among the
-- recipes you know and the ones the trainer teaches, then groups the points into steps:
-- "90 to 112: Elixir of Wisdom, 26 crafts". Buy mode prices everything; Farm mode leaves out
-- what you can gather yourself (herbs, ore, leather, cloth, meat) and lists it to farm instead.
--
-- Where the numbers come from:
--   gray level:   the game tells us when we read the profession window (maxTrivialLevel)
--   learn level:  from the trainer (open the trainer once); recipes never seen there are estimated
--   yellow level: estimated halfway between learn and gray (the game doesn't tell add-ons)
--   chance:       orange/yellow = always, then sliding down to nothing at gray

local _, HW = ...

local L = { who = nil, line = nil, target = nil, mode = "buy", spare = true }
local GOALS = { 75, 150, 225, 300 }
local FARMABLE = { [5] = true, [6] = true, [7] = true, [8] = true, [9] = true }  -- trade goods: cloth, leather, metal, meat, herb
local GUESS = 5000   -- 50 silver: stand-in price for ranking when an item has no price at all

function HW:IsFarmable(itemID)
  local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not get then return false end
  local ok, _, _, _, _, _, classID, subID = pcall(get, itemID)
  return ok and classID == 7 and FARMABLE[subID] or false
end

-- Learn, yellow and gray levels for one recipe. Returns learn, yellow, gray, estimated(bool).
function HW:RecipeLevels(r)
  if not r.gray then return nil end
  local tr = self:TrainerRecipe(r.name)
  local learn, est
  if tr then
    learn, est = math.max(1, tr.skill or 1), false     -- the trainer said (0 means no requirement)
  else
    learn, est = r.learnAt or math.max(1, r.gray - 45), true
  end
  local yellow = learn + math.floor((r.gray - learn) / 2)
  return learn, yellow, r.gray, est
end

local function Chance(s, learn, yellow, gray)
  if s < learn or s >= gray then return 0 end
  if s < yellow then return 1 end
  return (gray - s) / (gray - yellow)
end

-- Cost of one craft for ranking and for the totals. Returns rankCost, realCost, complete.
local function CraftCosts(r, farm)
  local rank, real, complete = 0, 0, true
  for _, rg in ipairs(r.reagents or {}) do
    if not (farm and HW:IsFarmable(rg[1])) then
      local p = HW:BuyPrice(rg[1])
      if p then rank = rank + p * rg[2]; real = real + p * rg[2]
      else rank = rank + GUESS * rg[2]; complete = false end
    end
  end
  return rank, real, complete
end

-- The route. Returns { steps = {...}, mats = {...}, total, complete, reached, note }.
function HW:LevelRoute(c, line, target, farm, spare)
  local pf = c.profs and c.profs[line]
  if not pf then return nil, "This character doesn't have that profession." end
  local start = pf.skill or 1
  local known = c.recipes and c.recipes[line] or {}
  local cands, anyGray = {}, false
  for id, r in pairs(HandiworkDB.recipes or {}) do
    if r.line == line and r.reagents and #r.reagents > 0 and not r.gather then
      if r.gray then anyGray = true end
      local isKnown = known[id] ~= nil
      local tr = self:TrainerRecipe(r.name)
      if r.gray and (isKnown or tr) then
        local learn, yellow, gray, est = self:RecipeLevels(r)
        local rank, real, complete = CraftCosts(r, farm)
        cands[#cands + 1] = { id = id, r = r, known = isKnown, train = (not isKnown) and tr or nil,
          learn = learn, yellow = yellow, gray = gray, est = est and not isKnown, rank = rank, real = real, complete = complete }
      end
    end
  end
  if not anyGray then
    return nil, "Open your " .. (pf.name or "profession") .. " window once with this version so Handiwork can read each recipe's skill range."
  end

  local steps, s, cur = {}, start, nil
  local capNote
  while s < target do
    if s >= (pf.max or 300) and not capNote then
      local nr = self:NextRank(pf, c.level)
      capNote = ("You need to train %s at %d to go past %d."):format(nr and nr.name or "the next rank", pf.max or 0, pf.max or 0)
    end
    local best, bestScore, bestChance
    for _, k in ipairs(cands) do
      local ch = Chance(s, k.learn, k.yellow, k.gray)
      if ch > 0 then
        local score = (k.rank + (k.train and not k.used and (k.train.cost or 0) / 20 or 0)) / ch
        if not best or score < bestScore then best, bestScore, bestChance = k, score, ch end
      end
    end
    if not best then break end
    best.used = true
    if not cur or cur.k ~= best then
      cur = { k = best, from = s, to = s, crafts = 0 }
      steps[#steps + 1] = cur
    end
    cur.crafts = cur.crafts + 1 / bestChance
    s = s + 1
    cur.to = s
  end

  -- round crafts up, add spares, total the materials
  local mats, order, total, complete = {}, {}, 0, true
  for _, st in ipairs(steps) do
    st.crafts = math.ceil(st.crafts * (spare and 1.1 or 1))
    st.cost = st.k.real * st.crafts + (st.k.train and st.k.train.cost or 0)
    total = total + st.cost
    if not st.k.complete then complete = false end
    for _, rg in ipairs(st.k.r.reagents) do
      if not mats[rg[1]] then mats[rg[1]] = 0; order[#order + 1] = rg[1] end
      mats[rg[1]] = mats[rg[1]] + rg[2] * st.crafts
    end
  end
  for _, k in ipairs(cands) do k.used = nil end
  local matList = {}
  for _, id in ipairs(order) do
    local have = self:Have(id)
    matList[#matList + 1] = { id = id, need = mats[id], have = have, buy = math.max(0, mats[id] - have),
      farm = farm and self:IsFarmable(id), price = self:BuyPrice(id) }
  end
  table.sort(matList, function(a, b)
    if (a.buy > 0) ~= (b.buy > 0) then return a.buy > 0 end
    return self:ItemName(a.id) < self:ItemName(b.id)
  end)
  local note
  if s < target then
    note = ("Your recipes run out at %d. Visit your trainer once so Handiwork knows what it teaches, or find recipes from vendors and drops."):format(s)
  end
  return { steps = steps, mats = matList, total = total, complete = complete, reached = s, start = start, note = note, capNote = capNote }
end

-- ---------- tab

local function Char()
  local cs = HandiworkDB.chars or {}
  return cs[L.who or UnitName("player")] or cs[UnitName("player")]
end

local route
function HW.BuildLeveling(p)
  local U = HW.ui
  L.whoDD = U.Dropdown(p, 130, function()
    local o = {}
    for _, c in ipairs(HW:Characters()) do o[#o + 1] = { text = HW.ClassColored(c.name, c.class), value = c.name } end
    return o
  end, function() return L.who or UnitName("player") end, function(v) L.who = v; L.line = nil; L.target = nil; HW:RefreshUI() end, "Character")
  L.whoDD:SetPoint("TOPLEFT", 2, -2)

  L.lineDD = U.Dropdown(p, 130, function()
    local o, c = {}, Char()
    for line, pf in pairs(c and c.profs or {}) do
      if pf.kind ~= "fishing" and not (pf.name or ""):lower():find("herbalism") and not (pf.name or ""):lower():find("skinning") then
        o[#o + 1] = { text = pf.name or tostring(line), value = line }
      end
    end
    table.sort(o, function(a, b) return a.text < b.text end)
    return o
  end, function() return L.line end, function(v) L.line = v; L.target = nil; HW:RefreshUI() end, "Profession")
  L.lineDD:SetPoint("LEFT", L.whoDD, "RIGHT", 6, 0)

  L.goalDD = U.Dropdown(p, 90, function()
    local o, c = {}, Char()
    local pf = c and L.line and c.profs[L.line]
    for _, g in ipairs(GOALS) do
      if not pf or g > (pf.skill or 0) then o[#o + 1] = { text = "to " .. g, value = g } end
    end
    return o
  end, function() return L.target end, function(v) L.target = v; HW:RefreshUI() end, "Goal")
  L.goalDD:SetPoint("LEFT", L.lineDD, "RIGHT", 6, 0)

  L.modeDD = U.Dropdown(p, 150, function()
    return { { text = "Buy everything", value = "buy" }, { text = "Farm what I can", value = "farm" } }
  end, function() return L.mode end, function(v) L.mode = v; HW:RefreshUI() end, "Mode")
  L.modeDD:SetPoint("LEFT", L.goalDD, "RIGHT", 6, 0)

  local spare = U.MakeFrame("CheckButton", nil, p, { "UICheckButtonTemplate" })
  spare:SetSize(24, 24)
  spare:SetPoint("LEFT", L.modeDD, "RIGHT", 6, 0)
  local st = U.Text(p, "GameFontHighlightSmall"); st:SetPoint("LEFT", spare, "RIGHT", 0, 0); st:SetText("+10% spare")
  spare:SetScript("OnClick", function(self) L.spare = self:GetChecked() and true or false; HW:RefreshUI() end)
  spare:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("+10% spare")
    GameTooltip:AddLine("Adds a few extra crafts, since yellow and green recipes don't always give a point.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  spare:SetScript("OnLeave", function() GameTooltip:Hide() end)
  L.spareCB = spare

  L.info = U.Text(p, "GameFontHighlightSmall", 0.85, 0.85, 0.85)
  L.info:SetPoint("TOPLEFT", 6, -32)
  L.info:SetPoint("RIGHT", p, "RIGHT", -6, 0)
  L.info:SetJustifyH("LEFT")

  -- steps, left
  L.steps = U.List(p, 38, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(28, 28); r.icon:SetPoint("LEFT", 2, 0)
    r.range = U.Text(r, "GameFontNormal"); r.range:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 0); r.range:SetWidth(70)
    r.range:SetJustifyH("LEFT")
    r.name = U.Text(r); r.name:SetPoint("LEFT", r.range, "RIGHT", 4, 0); r.name:SetPoint("RIGHT", -4, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.line2 = U.Text(r, "GameFontHighlightSmall", 0.75, 0.75, 0.75)
    r.line2:SetPoint("TOPLEFT", r.range, "BOTTOMLEFT", 0, -3); r.line2:SetPoint("RIGHT", -4, 0)
    r.line2:SetJustifyH("LEFT"); r.line2:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
      local k = self.data.k
      HW:RecipeTooltip(self, { id = k.id, r = k.r })
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(("Learn %d%s, yellow about %d, gray %d"):format(k.learn, k.est and " (estimated)" or "", k.yellow, k.gray), 0.7, 0.7, 0.7, true)
      if k.train then GameTooltip:AddLine("Learn it from your trainer for " .. HW:Money(k.train.cost) .. ".", 0.4, 1, 0.4, true) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, st)
    local k = st.k
    r.icon:SetTexture(k.r.icon or 134400)
    r.range:SetText(("%d-%d"):format(st.from, st.to))
    r.name:SetText(k.r.name or "?")
    local bits = { ("|cffffffff%d crafts|r"):format(st.crafts), HW:Money(st.cost) .. (k.complete and "" or " +?") }
    if k.train then bits[#bits + 1] = "|cff40ff40learn at trainer|r" end
    if k.est then bits[#bits + 1] = "|cff999999levels estimated|r" end
    r.line2:SetText(table.concat(bits, "   "))
  end)
  L.steps.frame:SetPoint("TOPLEFT", 0, -50)
  L.steps.frame:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -270, 34)

  -- materials, right
  local mh = U.Text(p, "GameFontNormal")
  mh:SetPoint("TOPLEFT", p, "TOPRIGHT", -244, -52)
  mh:SetText("Materials")
  L.mats = U.List(p, 20, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 2, 0)
    r.name = U.Text(r, "GameFontHighlightSmall"); r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0); r.name:SetPoint("RIGHT", -86, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.nums = U.Text(r, "GameFontHighlightSmall"); r.nums:SetPoint("RIGHT", -2, 0)
    r:SetScript("OnEnter", function(self)
      local d = self.data
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      pcall(GameTooltip.SetItemByID, GameTooltip, d.id)
      GameTooltip:AddLine(" ")
      GameTooltip:AddDoubleLine("Route needs", d.need, 1, 0.82, 0, 1, 1, 1)
      HW:AddHolderLines(GameTooltip, d.id)
      if d.buy > 0 then GameTooltip:AddDoubleLine(d.farm and "To farm" or "To buy", d.buy .. "  (" .. HW:Money(d.price and d.price * d.buy) .. ")", 1, 0.82, 0, 1, 0.5, 0.5) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    r.icon:SetTexture(HW:ItemIcon(d.id))
    r.name:SetText(HW:ItemName(d.id))
    if d.buy > 0 then
      r.nums:SetText((d.farm and "|cff80c0fffarm %d|r" or "|cffff6060buy %d|r"):format(d.buy))
    else
      r.nums:SetText(("|cff40ff40have %d|r"):format(d.need))
    end
  end)
  L.mats.frame:SetPoint("TOPLEFT", mh, "BOTTOMLEFT", 0, -4)
  L.mats.frame:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -24, 34)

  L.totals = U.Text(p, "GameFontHighlightSmall")
  L.totals:SetPoint("BOTTOMLEFT", 128, 10)
  L.totals:SetPoint("RIGHT", p, "RIGHT", -6, 0)
  L.totals:SetJustifyH("LEFT")

  local add = U.Button(p, "Add to queue", 120)
  add:SetPoint("BOTTOMLEFT", 2, 4)
  add:SetScript("OnClick", function()
    if not route then return end
    for _, st in ipairs(route.steps) do HW:QueueAdd(st.k.id, st.crafts) end
    HW:Log(("Leveling route added to the queue: %d steps."):format(#route.steps))
    HW:Say("Route added to the Planner queue. The Planner has the shopping list and Send to Auctionator.")
  end)
  add:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Add to queue")
    GameTooltip:AddLine("Puts every step in the Planner's crafting queue, where Craft next and Send to Auctionator work.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  add:SetScript("OnLeave", function() GameTooltip:Hide() end)
  L.add = add
end

function HW.RefreshLeveling()
  if not L.steps then return end
  local c = Char()
  if c then L.who = c.name end
  if c and (not L.line or not c.profs[L.line]) then
    L.line = nil
    for line, pf in pairs(c.profs) do
      if pf.kind == "primary" and c.recipes[line] and not (pf.name or ""):lower():find("mining") then L.line = line break end
    end
    if not L.line then for line, pf in pairs(c.profs) do if pf.kind == "cooking" or pf.kind == "firstaid" then L.line = line break end end end
  end
  local pf = c and L.line and c.profs[L.line]
  if pf and not L.target then
    for _, g in ipairs(GOALS) do if g > (pf.skill or 0) then L.target = g break end end
  end
  L.spareCB:SetChecked(L.spare)
  for _, dd in ipairs({ L.whoDD, L.lineDD, L.goalDD, L.modeDD }) do pcall(dd.Refresh, dd) end

  route = nil
  if not pf or not L.target then
    L.info:SetText("Pick a character and a crafting profession.")
    L.steps:SetData({}); L.mats:SetData({}); L.totals:SetText(""); L.add:Disable()
    return
  end
  local res, why = HW:LevelRoute(c, L.line, L.target, L.mode == "farm", L.spare)
  if not res then
    L.info:SetText(why or "No route.")
    L.steps:SetData({}); L.mats:SetData({}); L.totals:SetText(""); L.add:Disable()
    return
  end
  route = res
  local lines = { ("%s %d to %d."):format(pf.name or "", res.start, L.target) }
  if res.capNote then lines[#lines + 1] = "|cffffd100" .. res.capNote .. "|r" end
  if res.note then lines[#lines + 1] = "|cffff9060" .. res.note .. "|r" end
  if not HandiworkDB.trainer or not next(HandiworkDB.trainer) then lines[#lines + 1] = "|cff999999Tip: open your trainer once so the route knows what it teaches.|r" end
  L.info:SetText(table.concat(lines, "  "))
  L.steps:SetData(res.steps)
  L.mats:SetData(res.mats)
  local nCrafts = 0
  for _, st in ipairs(res.steps) do nCrafts = nCrafts + st.crafts end
  L.totals:SetText(("%d crafts, about %s%s%s"):format(nCrafts, HW:Money(res.total), res.complete and "" or " plus items with no price",
    L.mode == "farm" and " (not counting what you farm)" or ""))
  L.add:SetEnabled(#res.steps > 0)
end
