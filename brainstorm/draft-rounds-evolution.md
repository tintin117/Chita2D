# Draft Rounds redesign brainstorm

**Date:** 2026-12-01  
**Status:** Historical redesign notes. The shared-pool implementation supersedes the rules below where they differ.

The current catalog, growth curves, rune thresholds, and relic tuning live in [Draft](../scripts/draft.gd). [DraftPool](../scripts/draft_pool.gd) owns opening and regular shelf layouts and starting stock. [DraftRounds](../scripts/draft_rounds.gd) owns transaction validation, round payouts, and the boss claim window.

Add moves to the catalog and author at most one growth axis per move. Spawn delayed damage effects through `Spell.spawn` and resolve damage through `Spell.hit` so per-cast rune bonuses and F charge use the original cast slot. For new runes, set the tier, families, and modifiers in the catalog. The trial list determines availability. Relics use the same pool, with their combat triggers on the player. Run a match with `-- --draft-metrics` to emit the host's draft and combat summary at match end.

## Agreed direction

- Keep LMB, RMB, and ult. Split proposed branches into separate draftable skills that compete for the same slot. Skill levels follow one authored curve.
- Replace direct stat cards with equippable runes. Show equipped runes and their combos on the HUD.
- Characters level up automatically after N waves.
- A boss round occurs every 10 rounds. Bosses drop powerful relics. Each character has one relic slot, and relic strength scales with level.

## Skill and character scaling

Give each skill its own damage per hit or tick, hit cap, cast range, radius or width, cooldown or ult charge requirement, windup, duration, and control values where relevant. Each variant owns its icon and telegraph. Shared skill families can reuse code and art treatments.

Trial split for Lightning Bolt (prototype numbers):

| Variant | Base damage | Radius | Cooldown | Damage per character level past 1 |
| --- | ---: | ---: | ---: | ---: |
| Strike Bolt | 32 | 60 | 6s | +2 |
| Storm Bolt | 22 | 90 | 7s | +1 |

Keep coverage and cooldown fixed for these two variants. Other moves may declare a bounded growth curve for those axes. Tune actual hit area and telegraph together. Keep skill roll rarity and the existing soft pool per distinct variant. Automatic character levels do not consume pool copies.

Prototype N = 3 scheduled combat rounds. Include PvE, PvP, and boss rounds. Shops do not count and a lost round still counts. Survivors hit level 2 after round 3, level 3 after round 6, and level 4 after round 9. Start with +10 combat HP and +1 basic attack damage per level for the baseline kit. Replaced LMB weapons and skills use their own declared curves. Match HP is separate.

## Runes, combos and HUD

All four rune sockets are available from the opening shop. Two copies of the same rune can be equipped. Each copy occupies a socket and adds its own stats. Dual runes count toward both of their families. Families unlock at 2/4 and 4/4. A full set upgrades its family bonus. At capacity, choose which copy to swap and preview the result. Common, Rare, and Epic runes have relative roll weights of 1.0, 0.60, and 0.30.

Example: two Ward runes grant individual combat HP and armor bonuses. Together they grant a 25-point shield for 12 seconds at the start of each round. Fang grants 8% life steal and Gale adds 6% move speed. Mixed runes let players prioritize individual stats. The shop also offers standalone passives separately. Each player can equip one, displayed as a text tile on the combat bar.

HUD: four compact rune sockets above the combat bar, beside a distinct relic socket and the character level. Show family progress such as Ward 3/4, and light the family marker at either active threshold. Hover explains the individual rune and both thresholds. Show changes before a purchase.

## Match and boss cadence

Schedule: 1–3 opening camps, 4–9 arena fights, 10 personal boss. Later camps occur on 15, 25, 35, and so on. Bosses continue on 20, 30, and every tenth round. All other combat rounds are arena fights. Run a brief shop before round 1 and between combat rounds. Keep temporary walk-over arena items distinct from relics.

For the first pacing trial, cap early PvP losses at 12 match HP and keep early creep losses at 5. Six maximum PvP losses and three creep deaths add up to 87, so players starting at 100 can see the first boss. Increase PvP stakes after round 10. Longer matches or a harder early loss cap can be tuned after players have actually seen the relic system.

Every surviving player fights the same boss in their own yard. The boss starts in the same relative position with the same stats and attack sequence. Killing it drops a personal relic reward. Pick one of two relics and equip or replace the single relic. Relics scale automatically with character level. For example, Second Wind triggers once per fight when first falling below 30% combat HP and grants a shield of 15% max combat HP plus 1 percentage point per level, capped at 25%. No repeat procs, stacking, or extra input. An unsuccessful attempt receives no relic. Track how often relic access splits the lobby before tuning the boss and the reward.

## Player fit

- Primary: returning players learn distinct variants and plan a two-rune combo around the way they fight.
- Secondary: new players get predictable level gains and see combo activation on the HUD. They learn runes before the first relic arrives.
- Late mastery: compare a completed combo with stronger mixed rune stats, then pivot the single relic or a skill to suit the lobby.
- Protect action-focused players with three combat buttons, small equipment limits, and no required reroll for character levels.

## Proposed shared draft pool

Use finite stock per individual RMB skill, F ult, and rune. Prototype skill stock per match: RMB skills 8 Common / 5 Rare / 3 Epic copies per skill and F ults 3 per ult. Starter Hook is free. Each skill variant has its own stock.

Rune stock refills every intermission. Start the prototype with 16 Common / 12 Rare / 8 Epic copies per rune per shop. Count total acquisitions across the lobby during that intermission. A first copy, a copy purchased to upgrade or stack, and a claimed rune reward each use one unit. Equipped runes carry over independently of the refill. A dual rune consumes one copy and still counts toward both families.

Every available copy is one ticket when drawing within the eligible categories. Remove tier multipliers and bonuses for owning a copy from these draws. A card shown in a shop or reward choice reserves one physical copy. The host deals the opening offers and first shelf of each intermission one slot at a time, rotating who receives the first card. Bots draw and buy through the same pool.

Buying transfers a reservation to the build and consumes one unit of rune supply when the item is a rune. Swapping, elimination, or departure returns equipped skill copies and releases unclaimed reservations. Rerolling returns unlocked cards before dealing new ones. Allow one card lock per player, valid through the next intermission. Release unchosen rewards and other shop offers on ready or timeout. If an eligible category is empty, use another category in that shelf slot. If a pooled reward is unavailable, offer gold.

Show a pool list from the shop with the number left. Once current purchases exhaust the supply, show “Sold out this shop · back next shop.” If its remaining copies are all reserved, show that they are held in other shops. Keep sold-out entries out of the live offer slots.

Keep the host as the only writer. Each shop action commits gold, reservations, builds, and rune purchase counts together. For a rune, available to roll equals the current shop supply minus acquisitions in this shop and unclaimed reservations. A carried lock reserves a copy in the new supply. Skill stock remains available plus reserved plus equipped. The existing shop uses peer-local rolls and publishes equipped skill demand for weighting, so this requires changing the purchase path as well as the roll function.

## Q&A and open decision

| Decision | Direction |
| --- | --- |
| Branch when a skill levels vs split into variants | Separate draftable variants |
| Straight stats vs runes | Runes carry stats and form combos. Show them on the HUD. |
| Manual advancement vs automatic character level | Automatic after N waves. N = 3 scheduled combat rounds, including fights and bosses. |
| Major item slot | One scaling relic slot. Boss rounds at 10, 20, and so on. |
| Boss rewards | Personal clear against the same boss for everyone. Each player earns their own relic choice. |
| Shared pool reservation | Proposed. Reserve a copy when the card appears, or leave it available until someone buys it. |
