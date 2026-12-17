-- Handiwork: remembers every character's professions, recipes and cooldowns.
-- Saved account-wide, so any character can see all the others.
--   Skill levels:  read on login and whenever a skill changes.
--   Recipes:       read when you open that profession's window (the game only
--                  hands them out then). Open each profession once per character.
--   Cooldowns:     recipe cooldowns (transmutes and the like) from the profession
--                  window, plus any long cooldown in your spellbook (Repair All,
--                  camp features, the Legacy skill bump...).

local _, HW = ...

local CD_MIN = 20 * 60          -- spellbook cooldowns shorter than this aren't worth listing
local KIND = { "primary", "primary", "firstaid", "fishing", "cooking" }  -- order GetProfessions() returns

local function Plain(v)   -- a value the game lets us read
  if v == nil then return nil end
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

-- ---------- where things are saved

function HW:Me()
  local name = UnitName("player")
  HandiworkDB.chars = HandiworkDB.chars or {}
  local c = HandiworkDB.chars[name]
  if not c then
    c = { profs = {}, recipes = {}, missing = {}, cooldowns = {} }
    HandiworkDB.chars[name] = c
  end
  local _, class = UnitClass("player")
  c.name, c.class, c.level = name, class, UnitLevel("player")
  c.seen = time()
  return c
end

function HW:Recipe(id)   -- shared recipe facts (name, reagents, where to get it)
  HandiworkDB.recipes = HandiworkDB.recipes or {}
  local r = HandiworkDB.recipes[id]
  if not r then r = {}; HandiworkDB.recipes[id] = r end
  return r
end

-- ---------- skill levels

function HW:ScanProfessions()
  if not GetProfessions then return self:Log("No GetProfessions in this client.") end
  local c = self:Me()
  local found = {}
  local idx = { GetProfessions() }
  for slot = 1, 5 do
    local i = idx[slot]
    if i then
      local name, icon, skill, max, numSpells, offset, line, mod = GetProfessionInfo(i)
      if line then
        found[line] = true
        local p = c.profs[line] or {}
        c.profs[line] = p
        p.name, p.icon, p.skill, p.max, p.mod, p.kind = name, icon, skill, max, mod or 0, KIND[slot]
        p.spellOffset, p.numSpells = offset, numSpells
      end
    end
  end
  for line in pairs(c.profs) do      -- unlearned professions go away (recipes too)
    if not found[line] then
      self:Log("You no longer have " .. tostring(c.profs[line].name) .. "; forgetting its recipes.")
      c.profs[line] = nil
      c.recipes[line], c.missing[line] = nil, nil
    end
  end
  if self.RefreshUI then self:RefreshUI() end
end

-- ---------- recipes (profession window open)

local function TS(fn, ...)  -- call C_TradeSkillUI.fn if this client has it
  local f = C_TradeSkillUI and C_TradeSkillUI[fn]
  if not f then return nil end
  local ok, a, b, c, d = pcall(f, ...)
  if ok then return a, b, c, d end
  HW:Log("C_TradeSkillUI." .. fn .. " failed: " .. tostring(a))
end

function HW:ScanRecipes()
  if TS("IsTradeSkillLinked") or TS("IsTradeSkillGuild") or TS("IsNPCCrafting") then
    return self:Log("Profession window shows someone else's recipes; not saving them.")
  end
  local base = TS("GetBaseProfessionInfo")
  local line = base and base.professionID
  if not line or line == 0 then return self:Log("Profession window open, but no profession ID yet.") end

  local ids = TS("GetAllRecipeIDs")
  if not ids or #ids == 0 then ids = TS("GetFilteredRecipeIDs") end
  if not ids or #ids == 0 then return self:Log("No recipes listed yet for " .. tostring(base.professionName) .. ".") end

  local c = self:Me()
  local known, missing = {}, {}
  local now = time()
  for _, id in ipairs(ids) do
    local info = TS("GetRecipeInfo", id)
    if info and not info.isDummyRecipe and not info.isRecraft then
      local r = self:Recipe(id)
      r.name, r.icon, r.line, r.cat = info.name, info.icon, line, info.categoryID
      r.gather = info.isGatheringRecipe or nil
      -- for the leveling route: where it turns gray, and how many points a craft can give
      local gray = Plain(info.maxTrivialLevel)
      if gray and gray > 0 then r.gray = gray end
      r.skillUps = Plain(info.numSkillUps) or r.skillUps
      r.sourceType = Plain(info.sourceType) or r.sourceType
      if not r.reagents then
        local s = TS("GetRecipeSchematic", id, false)
        if s then
          r.out, r.outMin, r.outMax = s.outputItemID, s.quantityMin, s.quantityMax
          r.reagents = {}
          for _, slot in ipairs(s.reagentSlotSchematics or {}) do
            local first = slot.reagents and slot.reagents[1]
            if first and first.itemID then
              r.reagents[#r.reagents + 1] = { first.itemID, slot.quantityRequired or 1 }
            end
          end
        end
      end
      if info.learned then
        known[id] = info.relativeDifficulty or 3
        local cd, isDay, charges = TS("GetRecipeCooldown", id)
        cd, charges = Plain(cd), Plain(charges)
        if cd and cd > 0 and not (charges and charges > 0) then
          c.cooldowns["r" .. id] = { name = info.name, icon = info.icon, readyAt = now + cd, kind = "recipe" }
        elseif c.cooldowns["r" .. id] then
          c.cooldowns["r" .. id] = nil
        end
      else
        missing[id] = true
        if not r.source then
          local src = TS("GetRecipeSourceText", id)
          if src and src ~= "" then r.source = src end
        end
      end
    end
  end

  c.recipes[line], c.missing[line] = known, missing
  local p = c.profs[line] or {}
  c.profs[line] = p
  p.name = p.name or base.professionName
  if base.skillLevel and base.skillLevel > 0 then p.skill, p.max = base.skillLevel, base.maxSkillLevel end
  p.scanned = now

  local nk, nm = 0, 0
  for _ in pairs(known) do nk = nk + 1 end
  for _ in pairs(missing) do nm = nm + 1 end
  self:Log(("Read %s: %d known, %d not learned yet."):format(tostring(p.name), nk, nm))
  if self.RefreshUI then self:RefreshUI() end
end

-- ---------- long spellbook cooldowns (Repair All, camp features, Legacy skill bump...)

function HW:ScanSpellCooldowns()
  if InCombatLockdown() then return end
  if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_Spell and C_Spell.GetSpellCooldown) then return end
  local c = self:Me()
  local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  local nowT, nowG = time(), GetTime()
  local seen = {}
  for li = 1, C_SpellBook.GetNumSpellBookSkillLines() do
    local line = C_SpellBook.GetSpellBookSkillLineInfo(li)
    if line and not line.offSpecID then
      for i = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local item = C_SpellBook.GetSpellBookItemInfo(i, bank)
        local id = item and item.spellID
        if id and not item.isPassive then
          local cd = C_Spell.GetSpellCooldown(id)
          local start, dur = cd and Plain(cd.startTime), cd and Plain(cd.duration)
          if start and dur and dur >= CD_MIN and start > 0 then
            local key = "s" .. id
            seen[key] = true
            local readyAt = nowT + math.floor(start + dur - nowG)
            local old = c.cooldowns[key]
            if not old then self:Log(("Cooldown found: %s (%s), %d min left."):format(item.name, line.name or "?", math.floor((readyAt - nowT) / 60))) end
            c.cooldowns[key] = { name = item.name, icon = item.iconID, readyAt = readyAt, kind = "spell", tab = line.name }
          end
        end
      end
    end
  end
  for key, v in pairs(c.cooldowns) do   -- spell cooldowns that ended
    if v.kind == "spell" and not seen[key] and v.readyAt > nowT + 60 then c.cooldowns[key] = nil end
  end
end

-- ---------- helpers for the window

function HW:Characters()
  local list = {}
  for _, c in pairs(HandiworkDB.chars or {}) do list[#list + 1] = c end
  local me = UnitName("player")
  table.sort(list, function(a, b)
    if (a.name == me) ~= (b.name == me) then return a.name == me end
    return (a.name or "") < (b.name or "")
  end)
  return list
end

function HW:ItemCount(itemID)
  if C_Item and C_Item.GetItemCount then
    local ok, n = pcall(C_Item.GetItemCount, itemID, true)
    if ok then return Plain(n) or 0 end
  end
  if GetItemCount then return GetItemCount(itemID, true) or 0 end
  return 0
end

function HW:ItemName(itemID)
  local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
  if not n and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
  return n or ("item " .. itemID)
end

-- How many this character can make from what's in its bags and bank.
function HW:CanMake(recipeID)
  local r = HandiworkDB.recipes and HandiworkDB.recipes[recipeID]
  if not r or not r.reagents or #r.reagents == 0 then return nil end
  local n = math.huge
  for _, rg in ipairs(r.reagents) do
    n = math.min(n, math.floor(self:ItemCount(rg[1]) / rg[2]))
  end
  return n
end

function HW:DataReport()
  local out = {}
  for _, c in ipairs(self:Characters()) do
    local parts = {}
    for line, p in pairs(c.profs or {}) do
      local nk, nm = 0, 0
      for _ in pairs(c.recipes[line] or {}) do nk = nk + 1 end
      for _ in pairs(c.missing[line] or {}) do nm = nm + 1 end
      parts[#parts + 1] = ("%s[%s] %s/%s k%d m%d"):format(tostring(p.name), tostring(line), tostring(p.skill), tostring(p.max), nk, nm)
    end
    local ncd = 0
    for _ in pairs(c.cooldowns or {}) do ncd = ncd + 1 end
    out[#out + 1] = ("  %s (%s %s): %s; cooldowns %d"):format(c.name, tostring(c.class), tostring(c.level), table.concat(parts, ", "), ncd)
  end
  return "Characters:\n" .. table.concat(out, "\n")
end

-- ---------- events

local recipeTimer
local function ScanRecipesSoon()
  if recipeTimer then return end
  recipeTimer = true
  C_Timer.After(0.5, function()
    recipeTimer = nil
    HW:Safe("recipes", HW.ScanRecipes, HW)
  end)
end

local spellTimer
local function ScanSpellsSoon(delay)
  if spellTimer then return end
  spellTimer = true
  C_Timer.After(delay or 3, function()
    spellTimer = nil
    HW:Safe("spell cooldowns", HW.ScanSpellCooldowns, HW)
  end)
end

HW:AfterLoad(function()
  HandiworkDB.chars = HandiworkDB.chars or {}
  HandiworkDB.recipes = HandiworkDB.recipes or {}
end)

HW:On("PLAYER_ENTERING_WORLD", function()
  C_Timer.After(2, function()
    HW:Safe("professions", HW.ScanProfessions, HW)
    ScanSpellsSoon(1)
  end)
end)
HW:On("SKILL_LINES_CHANGED", function() HW:Safe("professions", HW.ScanProfessions, HW) end)
HW:On("CHAT_MSG_SKILL", function() C_Timer.After(0.5, function() HW:Safe("professions", HW.ScanProfessions, HW) end) end)
HW:On("PLAYER_LEVEL_UP", function() HW:Me() end)
HW:On("TRADE_SKILL_SHOW", ScanRecipesSoon)
HW:On("TRADE_SKILL_LIST_UPDATE", ScanRecipesSoon)
HW:On("TRADE_SKILL_DATA_SOURCE_CHANGED", ScanRecipesSoon)
HW:On("NEW_RECIPE_LEARNED", ScanRecipesSoon)
HW:On("SPELL_UPDATE_COOLDOWN", function() ScanSpellsSoon(10) end)
HW:On("PLAYER_REGEN_ENABLED", function() ScanSpellsSoon(2) end)
HW:On("PLAYER_LOGOUT", function() HW:Safe("logout", HW.Me, HW) end)
