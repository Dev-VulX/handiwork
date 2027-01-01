# Handiwork plan

Dave's call (Dec 17, 2026): build everything on the researched list, nothing cut.
Built in batches; each batch ships to WowUp and gets tested in game before we call it done.

Status: **built** = in the add-on, **tested** = Dave has seen it work in WoW Forever.

## Batch 0 (0.1 to 0.2)
| Feature | Status |
|---|---|
| Auto gathering tracking from professions, Cat Form pick | built, tested (Find Minerals) |
| Characters tab: skill bars, known / to learn | built |
| Recipes tab: skill-up colors, reagents, make count, missing recipes with source text | built |
| Cooldowns tab: transmutes, Repair All, camp features, Legacy skill bump | built |
| Debug log (right-click minimap button) | built |

## Batch 1 (0.3.0)
| Feature | Status |
|---|---|
| Planner: every known recipe, by profession or all, search | built |
| Best for skill-ups, with the cost of each point | built |
| Profit view (Auctionator prices, vendor if none) | built |
| Crafting queue across professions, +1 / +5, Craft next, counts down as you craft | built |
| Shopping list for the queue, counts all alts with Stashwise | built |
| Send to Auctionator shopping list | built |
| Smelting tab: smelt or sell, ore on all alts, skill-up flag | built |
| Skill bar with session gains and per hour | built |
| Alerts: cooldown ready, have everything for a queued craft | built |
| Next rank reminder (Journeyman / Expert / Artisan) | built |
| Trainer: remembers what's waiting, Learn all button | built |
| Stashwise API: item counts across alts (Stashwise 0.4.4) | built |

## Batch 2 (0.4.0)
| Feature | Status |
|---|---|
| Leveling tab: cheapest route to 75 / 150 / 225 / 300, steps with crafts and cost | built |
| Buy or Farm mode, +10% spare, Add to queue (then shopping list and Auctionator in the Planner) | built |
| Trainer remembers every recipe's skill and cost; Recipes tab shows it on missing recipes | built |
| Node tooltips: herb and ore skill, colored against yours; Skinning on dead beasts | built |
| Gathering tab: session nodes, per hour, items and gold per hour | built |
| Remembers what you gather in each zone; "your queue still needs" with where you found it | built |

Notes: the route uses the game's gray level for each recipe and the trainer's learn level;
yellow is estimated halfway. Vendor and drop recipes join the route once learned.

## Batch 3 (0.5.0)
| Feature | Status |
|---|---|
| Professions tab, one section per profession | built |
| Enchanting: disenchant preview on tooltips; bag list with disenchant or sell, Disenchant button | built |
| Alchemy: Philosopher's Stone (recipe, reagents, who knows it, who has one), transmute timers | built |
| Engineering: gadget list and movable gadget bar with cooldowns | built |
| Fishing: fishing bar (Cast, best lure, gear swap), no-lure warning, key bindings | built |
| Cooking: what you can cook now, buff foods first, Queue button | built |
| First Aid: bandages you can make, cloth on all characters | built |
| Cooldowns: Mail reagents to the alt with the cooldown (fills Send Mail, you click Send) | built |

Not built: Philosopher's Stone upgrade ranks. No source confirms Forever has them; the
recipe pages show the classic single recipe (Alchemy 225).

## Left out on purpose
World maps and farm routes (Gather Forever), guild crafter list (Last Watch add-on), auction scanning (Auctionator).

## 0.7.0 (branch "connect", not released)
| Feature | Status |
|---|---|
| Joins Test all with Last Watch, Tendwell and Stashwise | built |
| Keys have their own Handiwork section in Keybindings | built |
| Item tooltips say when the guild bank has it (needs Last Watch) | built |
| 0.7.1: beasts, alive or dead, say the Skinning they need and where they turn yellow, green and gray | built |

## 0.8.0 (branch "market-data", not released)
| Feature | Status |
|---|---|
| Prices and price history come from Worthwhile when it's on (WorthwhileAPI) | built |
| Profit counts the 5% auction cut, vendor-sold reagents and the usual price, not a one-off listing | built |
| Best profit, every recipe: all professions, learned or not | built |
| Recipe tooltips: usual price, low and high, rising or falling, sold a day | built |
