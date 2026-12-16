# T-002 Moving traps: sweeper and sinking bridge

Why: the terrain today is passive stat zones; only the geyser makes moments (reviewer). Timed, readable traps turn
every bonk near them into a possible clip (research mechanics #2, #8, #9).
Depends on: T-001

## Now
TerrainFeature kinds: reeds, sand, spring, fire, geyser. Nothing on the map moves.

## Change
Two new TerrainFeature kinds, placed on the Gauntlet:
- **sweeper**: a long arm that turns round a pivot at a steady speed. Touching it knocks you along its swing (no
  damage), hard enough to send an Off-Balance hero into the water.
- **sinking**: a stretch of ground that sinks on a cycle: solid, then it shakes and flashes for a warning, then it is
  water for a few seconds, then it rises again. Standing on it when it sinks drowns you.
Both run on `Terrain.clock`, like the geyser, so every peer computes the same thing, and each player's own peer applies
the effect to them. Bots route round them by weight.

## Do not change
The existing five kinds' rules, damage values.

## Done when
- [ ] Test: the sweeper's arm angle follows the clock, and a player inside the arm's reach gets a knock along the swing
- [ ] Test: a sinking feature reports water only in its sunk phase, and a warning phase comes before it
- [ ] The full relevant suites still pass
- [ ] Screenshot of each trap in a match on the Gauntlet

## Agent may decide
Speeds, timings, visuals, how many and where.

## Stop and ask me if
Dynamic water breaks the bot navigation in a way weights cannot fix.
