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

## Night log (2026-12-17)
- Review 1: PASS. 89/89 in the race suites and 189/189 in the other 10 suites. In about 210 random sweeper hits each:
  normal heroes drowned 0 times, Off-Balance heroes were rung out 92 times. A bot race with the traps took 106 s
  (93 s without them); bots drown now and then but never get stuck.
- Placed: two sinking patches between the causeway geysers, a sinking island in the Island Hop, a sinking patch on the
  Sand Cut, a sweeper on the Long Way and one on the Final Road.
- Choice made: the Sand Cut's second quicksand pool was removed (the first review of T-001 found walking the cut was no
  faster than the loop); the sinking patch is its risk now. Two rocks moved out of the sweepers' arcs after review.
- Known: Terrain.clock is each peer's own (the geyser model), so on a client the sinking timing can be a little off
  from the host's view of other players. Sweeper arms draw under heroes.
- Screenshots: backlog/reports/img/t002_*.jpg
