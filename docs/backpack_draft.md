# Backpack Draft (draft spec, branch `feature/draft-backpack`)

Draft Rounds as it is, plus one new job between rounds: **pack what you bought into a bag**.
Where an item sits decides how it fires and what it buffs. Every number here is a first guess, to tune after playtest.

## The bag
- Grid starts **4 × 3**. The shop sometimes offers **+1 row** or **+1 column** (gold), up to 6 × 5.
- **Everything bought takes cells**: weapon, skills, ult, passives, stats. Space is the real limit, not
  "one weapon / one skill" as today. You can own two weapons and three skills if they fit.
- Free rearranging and rotating during the shop phase only. Selling gives back half the cost.

## Shapes (by kind, rotatable)
| Kind    | Shape         | Cells |
|---------|---------------|-------|
| Stat    | 1×1           | 1 |
| Passive | 1×2           | 2 |
| Skill   | L (3 cells)   | 3 |
| Weapon  | 1×3 bar       | 3 |
| Ult     | 2×2           | 4 |

Starting bag: Bonk (weapon) on LMB, Hook (skill) on RMB. That leaves 6 of the 12 cells free.

## Hand cells: manual vs auto
- Two marked cells: **LMB** in the bottom-left corner, **RMB** in the bottom-right corner.
- A weapon or skill **covering a hand cell** is cast by you on that button.
- A weapon or skill **anywhere else auto-fires** at the **nearest enemy in range**, at 1.5× its cooldown.
- The ult works anywhere in the bag, always on **F**, and you can own one at most.
- If nothing covers LMB, you still have a bare-handed Bonk.

## Synergy rules
**Neighbour buffs.** Support items (the old stats, reworked) boost the weapons and skills they touch, edge to edge:
- Whetstone: +20% damage to items it touches
- Battery: −12% cooldown to items it touches
- Lens: +25% range / area to items it touches
- Tough Hide, Light Feet, Iron Skin stay global (they buff *you*, not neighbours).

**Row / column.** Some items reach a whole line:
- Banner (1×1): every weapon and skill in its **row** counts as +1 level
- Fuse (1×1): auto-firing items in its **column** fire together, as one volley
- Mirror (1×2): the first skill in its **row** also casts a weaker copy backwards

**Passives** (1×2) keep their global effect. They are bulky, so where you put them is a trade-off.

## What changes in code (rough)
- `Draft` build: `{id: level}` becomes `{id: {level, cell: Vector2i, rot: int}}` plus the bag size. Add
  `sanitize` checks for bounds, overlap and the one-ult limit, because peers send their builds.
- Shop UI: a drag-and-drop grid next to the offers. Bots pack greedily.
- Player: the kit grows past 3 slots. Auto-fired spells reuse the normal cast path with an aim toward the
  nearest enemy.

## Third pass (2026-12-15): every weapon and skill gives something of its own
- **Star cells**: each skill marks 2 cells (the notch of its L and the cell past its tip), and each weapon marks the cell
  past each end. Stars turn with the item. A star in the gap under a hand slot points at what that hand holds.
- **Links go both ways**: when a star lands on another weapon or skill, the two are linked and each gets the other's
  **gift**. Touching alone is not enough. Supports (Whetstone, Battery, War Banner) keep working by touch, as glue.
- **Gifts** (`Draft.GIFTS`): Hook = Refund (its cast takes 1.5 s off linked cooldowns), Rebound Shield = Shield on cast,
  Ember Field = Burn (hits burn for 1.5 s after a cast), Fan of Knives = Echo (a 40% copy a beat later),
  Lightning Strike = -20% cd, Keel Slam = +30% dmg, Illusion Orb = +1 level, Shadow Rush = Haste on cast,
  Arrow Rain = Volley (its cast makes linked items fire), Rift Bolt = Heal 3% on cast. Weapons give simpler ones
  (cd, dmg, level, burn, echo, volley). An item a Volley set off sets nothing else off, so there are no loops.
- **Shown**: stars are drawn on the bag (bright gold where they link, faint where they wait), each item wears a badge per
  gift it gets, hovering draws lines to its links, and the info line lists "Gets" and "Gives". Cards show the stars on
  the shape and the gift in its colour.
- Not yet: star patterns unique to each item (they come from the kind for now), and gifts for passives and ults.

## Second pass (2026-12-15, after the first playtest)
- **Hand slots are separate from the grid now**: LMB and RMB are two slots above a **5×4** grid (rows bought for 10 / 14
  gold, up to 5×6). A hand holds one weapon or skill whatever its shape. Each hand touches the two grid cells under it,
  so a Whetstone or Battery there buffs your hand skill. Dropping an item on a full hand trades their places if both fit.
  Everything in the grid that is a weapon or skill fires by itself. This replaces the corner hand cells described below.
- **Buffs you can see**: a support item draws a coloured bar on each edge it shares with a weapon or skill (orange
  Whetstone, teal Battery), and up into a hand slot. Boosted items wear small badges (orange = damage, teal = cooldown,
  gold = Banner level). A War Banner tints its row gold. Hovering an item lights up everything linked to it, and the info line
  spells out the boosts.
- **Icons everywhere**: hero icon art where it exists, a drawn glyph for everything else. Shop cards show the
  icon, the item's shape and its cell count. Stats that buff neighbours or rows are labelled "Support".

## First playable (2026-12-15), and where it differs from the plan above
- The hand cells are the **top** corners (LMB at top-left, RMB at top-right), so buying a row (added at the bottom)
  never moves them. The bag is always 4 columns wide: you can buy rows (8 / 12 / 16 gold, up to 4×6), not columns.
- The old stats are reworked: Heavy Hands is now **Whetstone** (touching: +20% damage per level), Quick Wits is now
  **Battery** (touching: −12% cooldown per level), and **War Banner** is new (its row: +1 level per Banner level, up to Lv 5).
  Lens, Fuse and Mirror are not built yet.
- Empty hands still give you the free Bonk and Hook. The starting Hook sits on RMB and fills the right-hand column.
- A new item packs itself on purchase: an empty hand first (a weapon tries LMB, a skill tries RMB), then the first free spot.
  Bots never rearrange their bags.
- Packing is mouse only: drag to move, right click (or R while dragging) to rotate, drop on Sell for half the price back.
- Code: `Draft` (bag rules, all pure functions; the layout travels inside the build under the `"bag"` key),
  `Player._tick_auto` / `_net_auto_cast` (auto-fire), and `DraftShop.BagPlate` (the grid). Tests: `tests/test_draft.gd`.

## Settled (2026-12-15)
- A skill on LMB replaces the basic attack (e.g. Lightning Bolt as your left click).
- Buying something you own levels it up, as today; it never takes a second spot.
- The bag shows only in the shop for this prototype.
