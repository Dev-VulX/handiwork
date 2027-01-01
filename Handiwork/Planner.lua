-- Handiwork: the Planner tab.
--   Left:  every recipe your characters know, for one profession or all of them, sorted by
--          skill-ups (with the cost of each point), by profit, or by name. +1 / +5 adds to the queue.
--   Right: the crafting queue (all professions together) with "Craft next", and the shopping
--          list for the whole queue: what you need, what your characters already hold, what to buy
--          and roughly what it costs. "Send to Auctionator" makes an Auctionator shopping list.

local _, HW = ...

local P = { line = "all", sort = "skillups", search = "" }
local SORTS = {
  { text = "Skill-ups first", value = "skillups" },
  { text = "Best profit", value = "profit" },
  { text = "Best profit, every recipe", value = "profitall" },
  { text = "Name", value = "name" },
}

local function Queue()
  HandiworkDB.queue = HandiworkDB.queue or {}
  return HandiworkDB.queue
end

function HW:QueueAdd(recipeID, n)
  local q = Queue()
  for _, e in ipairs(q) do
    if e.id == recipeID then
      e.n = math.max(0, (e.n or 0) + n)
      if e.n == 0 then self:QueueRemove(recipeID) end
      self:RefreshUI()
      return
    end
  end
  if n > 0 then q[#q + 1] = { id = recipeID, n = n } end
  local r = HandiworkDB.recipes[recipeID]
  self:Log(("Queue: %s%d %s."):format(n > 0 and "+" or "", n, r and r.name or tostring(recipeID)))
  self:RefreshUI()
end

function HW:QueueRemove(recipeID)
  local q = Queue()
  for i = #q, 1, -1 do if q[i].id == recipeID then table.remove(q, i) end end
  self:RefreshUI()
end

-- Every reagent the whole queue needs: list of { id, need, have, holders, buy, price }.
function HW:ShoppingList()
  local need, order = {}, {}
  for _, e in ipairs(Queue()) do
    local r = HandiworkDB.recipes[e.id]
    for _, rg in ipairs(r and r.reagents or {}) do
      if not need[rg[1]] then need[rg[1]] = 0; order[#order + 1] = rg[1] end
      need[rg[1]] = need[rg[1]] + rg[2] * (e.n or 0)
    end
  end
  local out = {}
  for _, id in ipairs(order) do
    local have, holders, all = self:Have(id)
    local price = self:BuyPrice(id)
    local buy = math.max(0, need[id] - have)
    out[#out + 1] = { id = id, need = need[id], have = have, holders = holders, all = all, buy = buy, price = price }
  end
  table.sort(out, function(a, b)
    if (a.buy > 0) ~= (b.buy > 0) then return a.buy > 0 end
    return HW:ItemName(a.id) < HW:ItemName(b.id)
  end)
  return out
end

-- ---------- building the tab

local U
function HW.BuildPlanner(p)
  U = HW.ui
  local Text, Button, List = U.Text, U.Button, U.List

  -- left: the recipe picker
  P.lineDD = U.Dropdown(p, 150, function()
    local o, seen = { { text = "All professions", value = "all" } }, {}
    for _, c in ipairs(HW:Characters()) do
      for line, pf in pairs(c.profs or {}) do
        if c.recipes[line] and next(c.recipes[line]) and not seen[line] then
          seen[line] = true
          o[#o + 1] = { text = pf.name or tostring(line), value = line }
        end
      end
    end
    table.sort(o, function(a, b) if a.value == "all" then return true elseif b.value == "all" then return false end return a.text < b.text end)
    return o
  end, function() return P.line end, function(v) P.line = v; HW:RefreshUI() end, "Profession")
  P.lineDD:SetPoint("TOPLEFT", 2, -2)

  P.sortDD = U.Dropdown(p, 130, function() return SORTS end, function() return P.sort end,
    function(v) P.sort = v; HW:RefreshUI() end, "Sort")
  P.sortDD:SetPoint("LEFT", P.lineDD, "RIGHT", 6, 0)

  local sb = U.MakeFrame("EditBox", nil, p, { "SearchBoxTemplate", "InputBoxTemplate" })
  sb:SetSize(140, 20); sb:SetAutoFocus(false)
  sb:SetPoint("TOPLEFT", 8, -32)
  sb:HookScript("OnTextChanged", function(self) P.search = (self:GetText() or ""):lower(); HW:RefreshUI() end)

  P.info = Text(p, "GameFontHighlightSmall", 0.8, 0.8, 0.8)
  P.info:SetPoint("LEFT", sb, "RIGHT", 10, 0)
  P.info:SetWidth(200); P.info:SetJustifyH("LEFT")

  P.recipes = List(p, 34, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(26, 26); r.icon:SetPoint("LEFT", 2, 0)
    r.name = Text(r); r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, -1); r.name:SetPoint("RIGHT", -70, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.line2 = Text(r, "GameFontHighlightSmall", 0.75, 0.75, 0.75)
    r.line2:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2); r.line2:SetPoint("RIGHT", -70, 0)
    r.line2:SetJustifyH("LEFT"); r.line2:SetWordWrap(false)
    r.add1 = Button(r, "+1", 30); r.add1:SetPoint("RIGHT", -34, 0)
    r.add5 = Button(r, "+5", 30); r.add5:SetPoint("RIGHT", -2, 0)
    r.add1:SetScript("OnClick", function() if r.data.who then HW:QueueAdd(r.data.id, 1) end end)
    r.add5:SetScript("OnClick", function() if r.data.who then HW:QueueAdd(r.data.id, 5) end end)
    r:SetScript("OnClick", function(self) if self.data.who then HW:QueueAdd(self.data.id, 1) end end)
    r:SetScript("OnEnter", function(self) HW:RecipeTooltip(self, self.data) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    r.icon:SetTexture(d.r.icon or (d.r.out and HW:ItemIcon(d.r.out)) or 134400)
    r.add1:SetShown(d.who ~= nil); r.add5:SetShown(d.who ~= nil)   -- can't queue what nobody knows
    local col = U.DIFF[d.diff] or U.DIFF[3]
    r.name:SetText(d.r.name or ("recipe " .. d.id))
    r.name:SetTextColor(col[1], col[2], col[3])
    local who = d.who and HW.ClassColored(d.who.name, d.who.class) or ("|cff999999" .. (d.prof or "Not learned") .. "|r")
    if P.sort == "skillups" then
      local chance = HW.SKILLUP_CHANCE[d.diff] or 0
      if chance == 0 then
        r.line2:SetText(who .. "  |cff888888no skill-ups|r")
      else
        r.line2:SetText(who .. "  " .. HW:Money(d.cost / chance) .. " per point" .. (d.complete and "" or " |cff888888(some prices missing)|r"))
      end
    else
      local profit = d.value and (d.value - d.cost)
      local pt = profit and ((profit >= 0 and "|cff40ff40+" or "|cffff5050") .. HW:Money(profit) .. "|r") or "|cff888888no sale price|r"
      local sells = d.sold and (d.sold >= 1 and ("  |cffaaaaaa%d sold a day|r"):format(math.floor(d.sold + 0.5)) or "  |cffff9040rarely sells|r") or ""
      r.line2:SetText(who .. "  " .. pt .. (d.complete and "" or " |cff888888(some prices missing)|r") .. sells)
    end
  end)
  P.recipes.frame:SetPoint("TOPLEFT", 0, -58)
  P.recipes.frame:SetPoint("BOTTOMRIGHT", p, "BOTTOM", -20, 4)

  -- right: the queue
  local qHead = Text(p, "GameFontNormal")
  qHead:SetPoint("TOPLEFT", p, "TOP", 0, -6)
  qHead:SetText("Crafting queue")
  P.qHead = qHead

  P.queue = List(p, 24, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(20, 20); r.icon:SetPoint("LEFT", 2, 0)
    r.name = Text(r, "GameFontHighlightSmall"); r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0); r.name:SetPoint("RIGHT", -96, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.n = Text(r); r.n:SetPoint("RIGHT", -70, 0)
    r.minus = Button(r, "-", 22); r.minus:SetPoint("RIGHT", -46, 0)
    r.plus = Button(r, "+", 22); r.plus:SetPoint("RIGHT", -24, 0)
    r.del = Button(r, "x", 22); r.del:SetPoint("RIGHT", -2, 0)
    r.minus:SetScript("OnClick", function() HW:QueueAdd(r.data.id, -1) end)
    r.plus:SetScript("OnClick", function() HW:QueueAdd(r.data.id, 1) end)
    r.del:SetScript("OnClick", function() HW:QueueRemove(r.data.id) end)
    r:SetScript("OnEnter", function(self) HW:RecipeTooltip(self, self.data) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    r.icon:SetTexture(d.r and d.r.icon or 134400)
    r.name:SetText((d.r and d.r.name or ("recipe " .. d.id)) .. (d.who and ("  |cff999999" .. d.who .. "|r") or ""))
    r.n:SetText("x" .. d.n)
  end)
  P.queue.frame:SetPoint("TOPLEFT", p, "TOP", 0, -24)
  P.queue.frame:SetPoint("RIGHT", p, "RIGHT", -24, 0)
  P.queue.frame:SetHeight(122)

  P.craft = Button(p, "Craft next", 100)
  P.craft:SetPoint("TOPLEFT", P.queue.frame, "BOTTOMLEFT", 0, -4)
  P.craft:SetScript("OnClick", function() HW:CraftNext() end)
  P.craft:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Craft next")
    GameTooltip:AddLine("Makes the first thing in the queue this character can make right now. Open that profession's window first.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  P.craft:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local clear = Button(p, "Clear queue", 100)
  clear:SetPoint("LEFT", P.craft, "RIGHT", 6, 0)
  clear:SetScript("OnClick", function() wipe(Queue()); HW:Log("Queue cleared."); HW:RefreshUI() end)
  P.status = Text(p, "GameFontHighlightSmall", 0.8, 0.8, 0.8)
  P.status:SetPoint("LEFT", clear, "RIGHT", 8, 0)
  P.status:SetPoint("RIGHT", p, "RIGHT", -4, 0)
  P.status:SetJustifyH("LEFT")

  -- right: shopping list
  local sHead = Text(p, "GameFontNormal")
  sHead:SetPoint("TOPLEFT", P.craft, "BOTTOMLEFT", 0, -10)
  sHead:SetText("Shopping list")
  P.sCount = Text(p, "GameFontHighlightSmall", 0.7, 0.7, 0.7)
  P.sCount:SetPoint("LEFT", sHead, "RIGHT", 8, 0)

  P.shop = List(p, 22, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 2, 0)
    r.name = Text(r, "GameFontHighlightSmall"); r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0); r.name:SetPoint("RIGHT", -130, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.nums = Text(r, "GameFontHighlightSmall"); r.nums:SetPoint("RIGHT", -2, 0)
    r:SetScript("OnEnter", function(self)
      local d = self.data
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      pcall(GameTooltip.SetItemByID, GameTooltip, d.id)
      GameTooltip:AddLine(" ")
      GameTooltip:AddDoubleLine("Queue needs", d.need, 1, 0.82, 0, 1, 1, 1)
      HW:AddHolderLines(GameTooltip, d.id)
      if d.buy > 0 then
        GameTooltip:AddDoubleLine("Still to get", d.buy, 1, 0.82, 0, 1, 0.4, 0.4)
        GameTooltip:AddDoubleLine("About", HW:Money(d.price and d.price * d.buy), 1, 0.82, 0, 1, 1, 1)
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(r, d)
    r.icon:SetTexture(HW:ItemIcon(d.id))
    r.name:SetText(HW:ItemName(d.id))
    if d.buy > 0 then
      r.nums:SetText(("%d / %d  |cffff6060get %d|r"):format(d.have, d.need, d.buy))
    else
      r.nums:SetText(("|cff40ff40%d / %d|r"):format(math.min(d.have, d.need), d.need))
    end
  end)
  P.shop.frame:SetPoint("TOPLEFT", sHead, "BOTTOMLEFT", 0, -4)
  P.shop.frame:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -24, 50)

  P.totals = Text(p, "GameFontHighlightSmall")
  P.totals:SetPoint("BOTTOMLEFT", p, "BOTTOM", 0, 32)
  P.totals:SetPoint("RIGHT", p, "RIGHT", -4, 0)
  P.totals:SetJustifyH("LEFT")

  local send = Button(p, "Send to Auctionator", 150)
  send:SetPoint("BOTTOMLEFT", p, "BOTTOM", 0, 4)
  send:SetScript("OnClick", function() HW:SendToAuctionator() end)
  P.send = send
end

-- Tooltip for a recipe row: the item, its reagents with counts, who knows it, and the money.
function HW:RecipeTooltip(owner, d)
  local r = d and d.r
  if not r then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if r.out then pcall(GameTooltip.SetItemByID, GameTooltip, r.out) else GameTooltip:AddLine(r.name or "?") end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Needs (per craft):", 1, 0.82, 0)
  for _, rg in ipairs(r.reagents or {}) do
    local have = self:Have(rg[1])
    local ok = have >= rg[2]
    GameTooltip:AddDoubleLine(("%dx %s"):format(rg[2], self:ItemName(rg[1])), ("have %d"):format(have),
      1, 1, 1, ok and 0.3 or 1, ok and 1 or 0.3, 0.3)
  end
  local knowers = self:Knowers(d.id, r.line)
  if #knowers > 0 then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Known by:", 1, 0.82, 0)
    for _, k in ipairs(knowers) do
      local col = HW.ui.DIFF[k.diff] or HW.ui.DIFF[3]
      GameTooltip:AddLine(self.ClassColored(k.c.name, k.c.class), col[1], col[2], col[3])
    end
  end
  local cost, complete = self:CraftCost(r)
  local value = self:CraftValue(r)
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine("Reagents cost", self:Money(cost) .. (complete and "" or " +?"), 1, 0.82, 0, 1, 1, 1)
  GameTooltip:AddDoubleLine("You'd get, after any auction cut", self:Money(value), 1, 0.82, 0, 1, 1, 1)
  if value then
    local pr = value - cost
    GameTooltip:AddDoubleLine("Profit", self:Money(pr), 1, 0.82, 0, pr >= 0 and 0.25 or 1, pr >= 0 and 1 or 0.3, 0.25)
  end
  local st = self:MarketStats(r.out)
  if st then
    if st.avg then GameTooltip:AddDoubleLine(("Usual price (%d days)"):format(st.days or 14), self:Money(st.avg), 1, 0.82, 0, 1, 1, 1) end
    if st.low and st.high then GameTooltip:AddDoubleLine("Low and high", self:Money(st.low) .. "  to  " .. self:Money(st.high), 1, 0.82, 0, 1, 1, 1) end
    if st.trend then GameTooltip:AddDoubleLine("Price is", st.trend == "up" and "rising" or st.trend == "down" and "falling" or "steady", 1, 0.82, 0, 1, 1, 1) end
    if st.sold then GameTooltip:AddDoubleLine("Sells about", ("%.1f a day"):format(st.sold), 1, 0.82, 0, 1, 1, 1) end
  end
  if not self:Worthwhile() and not self:HasAuctionator() then GameTooltip:AddLine("Install Auctionator and scan for auction prices.", 0.6, 0.6, 0.6, true) end
  GameTooltip:Show()
end

-- ---------- refresh

function HW.RefreshPlanner()
  if not P.recipes then return end
  for _, dd in ipairs({ P.lineDD, P.sortDD }) do pcall(dd.Refresh, dd) end

  -- recipes known by any character, best color wins
  local best = {}
  for _, c in ipairs(HW:Characters()) do
    for line, known in pairs(c.recipes or {}) do
      if P.line == "all" or P.line == line then
        for id, diff in pairs(known) do
          local b = best[id]
          if not b or diff < b.diff then best[id] = { diff = diff, who = c } end
        end
      end
    end
  end
  local data = {}
  local byProfit = P.sort == "profit" or P.sort == "profitall"
  local function Add(id, r, b, prof)
    local cost, complete = HW:CraftCost(r)
    local value = HW:CraftValue(r)
    local st = byProfit and HW:MarketStats(r.out)
    data[#data + 1] = { id = id, r = r, diff = b and b.diff or 3, who = b and b.who, prof = prof, cost = cost, complete = complete,
      value = value, profit = value and (value - cost) or nil, sold = st and st.sold }
  end
  local function Matches(name) return P.search == "" or (name or ""):lower():find(P.search, 1, true) end
  local made = {}   -- items someone can already make
  for id in pairs(best) do local r = HandiworkDB.recipes[id]; if r and r.out then made[r.out] = true end end
  for id, b in pairs(best) do
    local r = HandiworkDB.recipes[id]
    if r and not r.gather and r.reagents and #r.reagents > 0
      and Matches(r.name) then
      Add(id, r, b)
    end
  end
  local every = P.sort == "profitall" and HW:AllRecipes()
  if every then
    local only   -- the picked profession's name
    if P.line ~= "all" then
      for _, c in ipairs(HW:Characters()) do local pf = c.profs and c.profs[P.line]; if pf and pf.name then only = pf.name end end
    end
    for _, e in ipairs(every) do   -- matched by what they make; the data's recipe numbers aren't the game's
      if e.item and not made[e.item] and e.r and #e.r > 0 and (not only or only == e.prof) and Matches(e.name) then
        Add("all" .. tostring(e.id), { name = e.name, out = e.item, outMin = e.qty, outMax = e.qty, reagents = e.r }, nil, e.prof)
      end
    end
  end
  table.sort(data, function(a, b)
    if P.sort == "skillups" then
      local ca, cb = HW.SKILLUP_CHANCE[a.diff] or 0, HW.SKILLUP_CHANCE[b.diff] or 0
      if (ca > 0) ~= (cb > 0) then return ca > 0 end
      if ca > 0 then
        local pa, pb = a.cost / ca, b.cost / cb
        if pa ~= pb then return pa < pb end
      end
    elseif byProfit then
      if a.complete ~= b.complete then return a.complete end            -- a guess never outranks a real number
      local da, db = a.sold and a.sold < 1 or false, b.sold and b.sold < 1 or false
      if da ~= db then return db end                                    -- nor does something nobody buys
      if (a.profit ~= nil) ~= (b.profit ~= nil) then return a.profit ~= nil end
      if a.profit and a.profit ~= b.profit then return a.profit > b.profit end
    end
    return (a.r.name or "") < (b.r.name or "")
  end)
  P.recipes:SetData(data)
  if #data == 0 then
    P.info:SetText("Open each profession window once so Handiwork can read your recipes.")
  else
    P.info:SetText(#data .. " recipes." .. (P.sort == "profitall" and not every and " Every recipe needs Worthwhile's market data."
      or (HW:Worthwhile() or HW:HasAuctionator()) and "" or " No Auctionator: vendor prices."))
  end

  -- queue
  local qd = {}
  for _, e in ipairs(Queue()) do
    local r = HandiworkDB.recipes[e.id]
    local k = r and HW:Knowers(e.id, r.line)[1]
    qd[#qd + 1] = { id = e.id, n = e.n, r = r, who = k and k.c.name }
  end
  P.queue:SetData(qd)

  -- shopping list and totals
  local list = HW:ShoppingList()
  P.shop:SetData(list)
  local toBuy, unknown, nBuy = 0, false, 0
  for _, s in ipairs(list) do
    if s.buy > 0 then
      nBuy = nBuy + 1
      if s.price then toBuy = toBuy + s.price * s.buy else unknown = true end
    end
  end
  local sells, cost = 0, 0
  for _, e in ipairs(Queue()) do
    local r = HandiworkDB.recipes[e.id]
    if r then
      sells = sells + (HW:CraftValue(r) or 0) * e.n
      cost = cost + HW:CraftCost(r) * e.n
    end
  end
  local all = list[1] and list[1].all
  P.sCount:SetText(#list == 0 and "" or (all and "counting all your characters" or "this character only (Stashwise counts all)"))
  if #qd == 0 then
    P.totals:SetText("Add recipes with +1 or +5 to build a queue.")
  else
    P.totals:SetText(("To buy: %s%s   Queue sells for %s   Profit %s"):format(HW:Money(toBuy), unknown and " +?" or "",
      HW:Money(sells), HW:Money(sells - cost)))
  end
  P.send:SetEnabled(nBuy > 0)
end

-- Open the Planner on one profession (by name, e.g. "alchemy") and sort.
function HW:ShowInPlanner(word, sort)
  P.line = "all"
  for _, c in ipairs(self:Characters()) do
    for line, pf in pairs(c.profs or {}) do
      if (pf.name or ""):lower():find(word, 1, true) then P.line = line end
    end
  end
  P.sort = sort or P.sort
  self:OpenTab(4)
end

-- ---------- Craft next

function HW:CraftNext()
  local TS = C_TradeSkillUI
  if not (TS and TS.CraftRecipe and TS.GetBaseProfessionInfo) then
    self:Log("Craft next: this client has no C_TradeSkillUI.CraftRecipe.")
    P.status:SetText("The game won't let Handiwork craft here.")
    return
  end
  local ok, base = pcall(TS.GetBaseProfessionInfo)
  local openLine = ok and base and base.professionID
  local me = self:Me()
  local wantLine
  for _, e in ipairs(Queue()) do
    local r = HandiworkDB.recipes[e.id]
    if r and me.recipes[r.line] and me.recipes[r.line][e.id] then
      local can = self:CanMake(e.id) or 0
      if can > 0 then
        if openLine ~= r.line then
          wantLine = wantLine or (me.profs[r.line] and me.profs[r.line].name)
        else
          local n = math.min(can, e.n)
          local ok2, err = pcall(TS.CraftRecipe, e.id, n)
          self:Log(("Craft next: %s x%d %s"):format(r.name or e.id, n, ok2 and "started" or ("failed: " .. tostring(err))))
          P.status:SetText(ok2 and ("Making " .. n .. " " .. (r.name or "")) or "The game refused. See the debug log.")
          return
        end
      end
    end
  end
  if wantLine then
    P.status:SetText("Open your " .. wantLine .. " window first.")
  else
    P.status:SetText("Nothing in the queue this character can make yet.")
  end
end

-- Each finished craft takes one off the queue.
HW:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
  if unit ~= "player" or not spellID then return end
  for _, e in ipairs(Queue()) do
    if e.id == spellID then
      local r = HandiworkDB.recipes[e.id]
      e.n = e.n - 1
      HW:Log(("Crafted %s; %d left in the queue."):format(r and r.name or tostring(e.id), math.max(e.n, 0)))
      if e.n <= 0 then HW:QueueRemove(e.id) else HW:RefreshUI() end
      return
    end
  end
end)

-- ---------- Auctionator shopping list

function HW:SendToAuctionator()
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not (api and api.CreateShoppingList) then
    P.status:SetText("Auctionator isn't installed (or is too old).")
    return self:Log("Send to Auctionator: no Auctionator.API.v1.CreateShoppingList.")
  end
  local terms = {}
  for _, s in ipairs(self:ShoppingList()) do
    if s.buy > 0 then
      local name = self:ItemName(s.id)
      local term
      if api.ConvertToSearchString then
        local ok, t = pcall(api.ConvertToSearchString, "Handiwork", { searchString = name, isExact = true, quantity = s.buy })
        if ok then term = t end
      end
      terms[#terms + 1] = term or ('"' .. name .. '"')
    end
  end
  local ok, err = pcall(api.CreateShoppingList, "Handiwork", "Handiwork queue", terms)
  self:Log(("Send to Auctionator: %d items, %s"):format(#terms, ok and "list made" or ("failed: " .. tostring(err))))
  P.status:SetText(ok and "Auctionator list \"Handiwork queue\" is ready at the auction house." or "Auctionator refused. See the debug log.")
end
