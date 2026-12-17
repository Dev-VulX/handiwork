-- Handiwork: mail the reagents for a cooldown to the character who has it.
-- At a mailbox, the Cooldowns tab shows a "Mail reagents" button on another character's recipe
-- cooldowns (transmutes and the like). Clicking it fills in Blizzard's Send Mail page: the name,
-- a subject, and the reagents from your bags (splitting stacks to the exact amount).
-- You check it and click Send yourself.

local _, HW = ...

function HW:MailboxOpen()
  return MailFrame and MailFrame:IsShown() and true or false
end

local function FindSlots(itemID)
  local out = {}
  local C = C_Container
  for bag = 0, 4 do
    for slot = 1, C.GetContainerNumSlots(bag) or 0 do
      local info = C.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID and not info.isLocked then out[#out + 1] = { bag, slot, info.stackCount or 1 } end
    end
  end
  table.sort(out, function(a, b) return a[3] > b[3] end)
  return out
end

function HW:MailReagents(charName, recipeID, crafts)
  local r = HandiworkDB.recipes[recipeID]
  if not (r and r.reagents) then return self:Say("Handiwork doesn't know that recipe's reagents yet.") end
  if not self:MailboxOpen() then return self:Say("Open a mailbox first.") end
  if not (C_Container and ClickSendMailItemButton and SendMailNameEditBox) then
    return self:Log("Mail reagents: the mail functions aren't there in this client.")
  end
  crafts = crafts or 1
  -- open the Send Mail page
  if MailFrameTab2 and not (SendMailFrame and SendMailFrame:IsShown()) then MailFrameTab2:Click() end
  SendMailNameEditBox:SetText(charName)
  if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText("Reagents: " .. (r.name or "")) end

  local attach, missing = 0, {}
  local steps = {}
  for _, rg in ipairs(r.reagents) do
    local need = rg[2] * crafts
    for _, s in ipairs(FindSlots(rg[1])) do
      if need <= 0 then break end
      local take = math.min(need, s[3])
      steps[#steps + 1] = { rg[1], s[1], s[2], take, s[3] }
      need = need - take
    end
    if need > 0 then missing[#missing + 1] = need .. " " .. self:ItemName(rg[1]) end
  end
  -- attach one at a time, waiting a moment between, so the game keeps up
  for i, st in ipairs(steps) do
    C_Timer.After((i - 1) * 0.4, function()
      if attach >= 12 then return end
      ClearCursor()
      if st[4] < st[5] then
        C_Container.SplitContainerItem(st[2], st[3], st[4])   -- just the amount needed, on the cursor
      else
        C_Container.PickupContainerItem(st[2], st[3])
      end
      attach = attach + 1
      ClickSendMailItemButton(attach)
    end)
  end
  self:Log(("Mail reagents for %s to %s: %d stacks%s."):format(r.name or "?", charName, #steps,
    #missing > 0 and (", missing " .. table.concat(missing, ", ")) or ""))
  if #missing > 0 then
    self:Say("Short of " .. table.concat(missing, ", ") .. ". The rest is attached; check it, then click Send.")
  else
    self:Say(("Reagents for %s are attached for %s. Check it, then click Send."):format(r.name or "?", charName))
  end
end

HW:On("MAIL_SHOW", function() HW:RefreshUI() end)
HW:On("MAIL_CLOSED", function() HW:RefreshUI() end)
