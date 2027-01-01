-- Handiwork: prices and counts, shared by the Planner and Smelting tabs.
--   Prices: Worthwhile's market data when it's installed (optional; it owns the prices and the
--           price history), else Auctionator's last scan, else the vendor price.
--   Counts: every character's bags, bank and mail when Stashwise is installed (optional),
--           else this character's bags and bank.

local _, HW = ...

local CALLER = "Handiwork"

function HW:HasAuctionator()
  return Auctionator and Auctionator.API and Auctionator.API.v1
    and Auctionator.API.v1.GetAuctionPriceByItemID and true or false
end

function HW:HasStashwise()
  return StashwiseAPI and StashwiseAPI.ItemCount and true or false
end

-- Worthwhile: the market data. WorthwhileAPI version 1 or later:
--   Price(id)    -> what it sells for at the auction house now, copper each, or nil
--   BuyPrice(id) -> the cheapest way to get one (a vendor that sells it, or the auction house), or nil
--   Stats(id)    -> { avg, low, high, sold (a day), days, trend = "up"/"down"/"steady" }, or nil
--   Recipes()    -> every recipe in the game: { { id, name, prof, item, qty, r = { { id, n } } } }, or nil
local wwLogged = {}
function HW:Worthwhile()
  local W = _G.WorthwhileAPI
  if type(W) == "table" and (tonumber(W.VERSION) or 0) >= 1 then return W end
end
local function AskWorthwhile(fn, ...)
  local W = HW:Worthwhile()
  if not W or type(W[fn]) ~= "function" then return nil end
  local ok, v = pcall(W[fn], ...)
  if ok then return v end
  if not wwLogged[fn] then wwLogged[fn] = true; HW:Log("ERROR asking Worthwhile for " .. fn .. ": " .. tostring(v)) end
end
function HW:MarketStats(itemID)
  local s = itemID and AskWorthwhile("Stats", itemID)
  return type(s) == "table" and s or nil
end
function HW:AllRecipes()
  local t = AskWorthwhile("Recipes")
  return type(t) == "table" and t or nil
end

-- Last Watch: how many of something are in the guild bank, there for the asking. 0 when it isn't on or hasn't seen the bank.
function HW:HasLastWatch() local L = _G.LastWatch; return type(L) == "table" and L.Bank and L.Bank.OnHand and true or false end
function HW:GuildBankHas(itemID)
  if not itemID or not self:HasLastWatch() then return 0 end
  local ok, n = pcall(_G.LastWatch.Bank.OnHand, itemID)
  if not ok then self:Log("ERROR asking Last Watch: " .. tostring(n)) end
  return ok and type(n) == "number" and n or 0
end

local function SellPrice(itemID)
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not get then return nil end
  local ok, _, _, _, _, _, _, _, _, _, _, sell = pcall(get, itemID)
  if ok and type(sell) == "number" and sell > 0 then return sell end
end
HW.VendorSellPrice = SellPrice

-- Auction price in copper, or nil.
local ahLogged
function HW:AHPrice(itemID)
  if not itemID then return nil end
  local w = AskWorthwhile("Price", itemID)
  if type(w) == "number" and w > 0 then return w end
  if not self:HasAuctionator() then return nil end
  local ok, p = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, CALLER, itemID)
  if ok and type(p) == "number" and p > 0 then return p end
  if not ok and not ahLogged then ahLogged = true; self:Log("Auctionator price lookup failed: " .. tostring(p)) end
end

-- Best price for one item: auction, else vendor. Returns copper (or nil), and "ah"/"vendor".
function HW:Price(itemID)
  local ah = self:AHPrice(itemID)
  if ah then return ah, "ah" end
  local v = SellPrice(itemID)
  if v then return v, "vendor" end
  return nil
end

-- What getting one costs: a vendor that sells it, or the auction house, whichever is cheaper.
function HW:BuyPrice(itemID)
  local w = itemID and AskWorthwhile("BuyPrice", itemID)
  if type(w) == "number" and w > 0 then return w end
  return (self:Price(itemID))
end

-- How many you hold. Returns total, holders list ({name, class, total, bags, bank, mail}), allAlts.
function HW:Have(itemID)
  if self:HasStashwise() then
    local ok, total, list = pcall(StashwiseAPI.ItemCount, itemID)
    if ok and type(total) == "number" then return total, list or {}, true end
    self:Log("Stashwise count failed for item " .. tostring(itemID) .. ": " .. tostring(total))
  end
  local n = self:ItemCount(itemID)
  local _, class = UnitClass("player")
  return n, (n > 0) and { { name = UnitName("player"), class = class, total = n, me = true } } or {}, false
end

-- "1g 20s 5c" with the game's coin pictures when it has them.
function HW:Money(copper)
  if not copper then return "|cff888888?|r" end
  local neg = copper < 0
  copper = math.floor(math.abs(copper) + 0.5)
  local s
  if GetCoinTextureString then
    local ok, t = pcall(GetCoinTextureString, copper)
    if ok and t then s = t end
  end
  if not s then
    local g, sv, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "|cffffd700g|r" end
    if sv > 0 then parts[#parts + 1] = sv .. "|cffc7c7cfs|r" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "|cffeda55fc|r" end
    s = table.concat(parts, " ")
  end
  return (neg and "-" or "") .. s
end

function HW:ItemIcon(itemID)
  if C_Item and C_Item.GetItemIconByID then
    local ok, i = pcall(C_Item.GetItemIconByID, itemID)
    if ok and i then return i end
  end
  if GetItemInfoInstant then
    local ok, _, _, _, _, icon = pcall(GetItemInfoInstant, itemID)
    if ok and icon then return icon end
  end
  return 134400
end

-- Holders as one short line: "Regon 30, Vael 10".
function HW:HoldersText(list, max)
  local parts = {}
  for i, h in ipairs(list or {}) do
    if i > (max or 4) then parts[#parts + 1] = "..." break end
    parts[#parts + 1] = (self.ClassColored and self.ClassColored(h.name, h.class) or h.name) .. " " .. h.total
  end
  return table.concat(parts, ", ")
end

-- Tooltip lines: who holds it and where.
function HW:AddHolderLines(tt, itemID)
  local total, list, all = self:Have(itemID)
  tt:AddLine(all and "Your characters have " .. total or "This character has " .. total, 1, 0.82, 0)
  for _, h in ipairs(list) do
    local where = {}
    if (h.bags or 0) > 0 then where[#where + 1] = "bags " .. h.bags end
    if (h.bank or 0) > 0 then where[#where + 1] = "bank " .. h.bank end
    if (h.mail or 0) > 0 then where[#where + 1] = "mail " .. h.mail end
    tt:AddDoubleLine(self.ClassColored and self.ClassColored(h.name, h.class) or h.name,
      h.total .. (#where > 0 and ("  (" .. table.concat(where, ", ") .. ")") or ""), 1, 1, 1, 1, 1, 1)
  end
  local gb = self:GuildBankHas(itemID)
  if gb > 0 then tt:AddLine("The guild bank has " .. gb .. ". Ask for it in Last Watch.", 0.25, 1, 0.25, true) end
  if not all then tt:AddLine("Install Stashwise to count all your characters.", 0.6, 0.6, 0.6, true) end
end

-- ---------- recipe math (used by the Planner and alerts)

-- Average number made per craft.
function HW:MadePer(r)
  local lo, hi = r.outMin or 1, r.outMax or r.outMin or 1
  if lo < 1 then lo = 1 end
  if hi < lo then hi = lo end
  return (lo + hi) / 2
end

-- Cost of the reagents for one craft. Returns copper, and true if every reagent had a price.
function HW:CraftCost(r)
  local cost, complete = 0, true
  for _, rg in ipairs(r.reagents or {}) do
    local p = self:BuyPrice(rg[1])
    if p then cost = cost + p * rg[2] else complete = false end
  end
  return cost, complete
end

-- What one craft puts in your pocket: the auction price after the 5% cut, or the vendor if that's more.
-- With Worthwhile's history, a price above its usual one counts as the usual one, so one silly
-- listing can't make a recipe look like a moneymaker. nil if unknown.
HW.AH_KEEP = 0.95
function HW:CraftValue(r)
  if not r.out then return nil end
  local ah, best = self:AHPrice(r.out), SellPrice(r.out)
  if ah then
    local st = self:MarketStats(r.out)
    if st and st.avg and st.avg > 0 then ah = math.min(ah, st.avg) end
    ah = ah * self.AH_KEEP
    if not best or ah > best then best = ah end
  end
  return best and best * self:MadePer(r)
end

-- Chance of a skill point by recipe color (orange, yellow, green, gray).
HW.SKILLUP_CHANCE = { [0] = 1, [1] = 0.75, [2] = 0.25, [3] = 0 }

-- Which of your characters know a recipe, best color first: { {c=, diff=} }.
function HW:Knowers(recipeID, line)
  local out = {}
  for _, c in ipairs(self:Characters()) do
    local diff = c.recipes and c.recipes[line] and c.recipes[line][recipeID]
    if diff then out[#out + 1] = { c = c, diff = diff } end
  end
  table.sort(out, function(a, b) return a.diff < b.diff end)
  return out
end

function HW:MarketReport()
  local q = HandiworkDB.queue or {}
  local nq = 0
  for _, e in ipairs(q) do nq = nq + (e.n or 0) end
  return ("Prices: Worthwhile %s, Auctionator %s.  Counts: Stashwise %s.  Queue: %d recipes, %d crafts.  Recipes saved: %d.")
    :format(self:Worthwhile() and ("yes (API " .. tostring(self:Worthwhile().VERSION) .. ", " .. #(self:AllRecipes() or {}) .. " recipes)") or "no",
      self:HasAuctionator() and "yes" or "no",
      self:HasStashwise() and ("yes (API " .. tostring(StashwiseAPI.VERSION) .. ")") or (StashwiseAPI and "too old, update Stashwise" or "no"),
      #q, nq, (function() local n = 0 for _ in pairs(HandiworkDB.recipes or {}) do n = n + 1 end return n end)())
end
