# Handiwork

Profession add-on for WoW Forever, one add-on with a section for each profession.
Download the newest zip from Releases and unzip it into
`World of Warcraft\_forever_\Interface\AddOns`.

Open it from the minimap button (right-click for the debug log) or the add-on button by the minimap.

## Tabs (0.5.0)

**Tracking:** keeps your gathering tracking turned on.
- Picks it from your professions on its own (Find Herbs for herbalists, Find Minerals for miners).
- Turns it back on after login, death and combat.
- Druids can pick a different tracking for Cat Form, and it swaps as you shift.
- Options along the bottom: minimap button, skill bar, alerts, Learn all at trainers.

**Characters:** every character you've logged in, with each profession's skill bar, recipes known and
still to learn, when the next rank is ready to train, and how many recipes are waiting at the trainer.

**Recipes:** pick a character and profession. Skill-up colors, reagents, how many you can make,
and every missing recipe with the game's own "where to get it" text.

**Planner:** every recipe your characters know.
- Sort by skill-ups (with what each point costs), by profit, or by name.
- +1 / +5 adds to the crafting queue (all professions in one queue).
- Craft next makes the first thing you can make right now (open that profession's window first).
- Shopping list for the whole queue: what you need, what your characters hold, what to buy, and the cost.
- Send to Auctionator makes a "Handiwork queue" shopping list at the auction house.

**Leveling:** the cheapest way from your skill now to 75, 150, 225 or 300.
- Steps like "90-130: Elixir of Wisdom, 102 crafts", using recipes you know and ones your trainer teaches.
- Buy everything, or Farm what I can (herbs, ore, leather, cloth and meat left for you to gather).
- +10% spare for the crafts that don't give a point. Add to queue sends it all to the Planner.
- Open the profession window and the trainer once so it knows each recipe's skill range.

**Gathering:** nodes and gold per hour this session, what you've gathered in this zone, and the
gathered items your queue still needs, with the zones you've found them in.
Herb and ore tooltips show the skill they need; dead beasts show the Skinning they need.

**Smelting:** smelt or sell? Compares ore and bar prices for everything your miners can smelt,
counts the ore on all your characters, and flags smelts that still give skill-ups.

**Professions:** a section for each profession.
- Enchanting: what everything in your bags disenchants into, worth vs. selling, and a Disenchant button.
  Item tooltips show what an item disenchants into (when one of your characters enchants).
- Alchemy: the Philosopher's Stone (recipe, reagents, who has one) and transmute timers.
- Engineering: your gadgets, bombs and bots, and a movable gadget bar.
- Fishing: a fishing bar with Cast, your best lure and a gear swap; warns when the pole has no lure.
  Key Bindings > Handiwork has Cast fishing and Put a lure on your pole.
- Cooking: what you can cook now, buff foods first. First Aid: bandages and the cloth you hold.

**Cooldowns:** transmutes and other recipe cooldowns, plus long spell cooldowns
(Repair All, camp features, the Legacy skill bump), for every character, with time left. At a mailbox, "Mail reagents" fills in a letter to the
alt with the cooldown; you check it and click Send.

**Also:** a small skill bar with points gained this session, alerts when a cooldown is ready or
you have everything for something in the queue, and a Learn all button at profession trainers.

Optional: **Auctionator** for auction prices, **Stashwise** (0.4.4 or newer) to count every character.

## Good to know
- Log in each character once so it shows up.
- Open each profession window once per character so Handiwork can read its recipes
  (the game only shares them while that window is open).
- The **Debug log** button shows everything Handiwork did, ready to copy and paste.

## Errors get saved

An error recorder ships in all of Dave's add-ons (Last Watch, Tendwell, Stashwise, Handiwork, See You Soon, Chat Scribe). Any error one of them hits is saved with the add-on, version, message, where it happened and how often, in that add-on's own file in `WTF\Account\<account>\SavedVariables`. The first time a new error happens, a small notice pops up with a **Show errors** button; to copy the list, click in the window and press Ctrl+A, then Ctrl+C.

**Sending them in:** off unless you switch it on, in this add-on's settings or under Options > AddOns > Add-on errors. Errors then go to the person who makes the add-on: one at a time, slowly, each different one once, with a count and your character's name. Nothing else is sent.
