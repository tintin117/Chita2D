# T-001 Gauntlet: a hand-built obstacle race track

Why: every critic and the research agree that the Slop Race fails because its gates are random points on a flat arena
with no hazards and nothing to learn. Dota Run, Fall Guys and Pudge Wars use a narrow, dangerous, fixed track instead.
Approved tonight by the owner's message of 2026-12-17 ("you can redesign the level", "the race is not quite good yet").
Depends on: nothing

## Now
Slop Race rolls 8 random gates on any arena. Respawn goes to the spawn farthest from enemies, which can put a racer
next to their next gate by luck.

## Change
- New arena "Gauntlet" (`scenes/levels/gauntlet.tscn`, the HD desert art), added at the end of `Arenas.LIST`. It is
  built once by a generator script (`tools/levels/build_gauntlet.gd`), so it is a normal painted scene the team can
  edit afterwards.
- A one-way winding track from a start plaza to a finish plaza, over deadly water, in sections:
  1. a wide start road with reeds and quicksand
  2. a long narrow causeway with geysers on it
  3. a checkpoint plaza
  4. a fire corridor
  5. an island hop where the short way needs dashes over gaps and the long way walks round
  6. a final straight with a risky shortcut
- The checkpoints are markers in the scene, under a `Checkpoints` node, in order; the last one is the finish.
- On an arena with checkpoints, Slop Race uses them instead of random gates.
- Racers respawn at the last checkpoint they cleared (on every arena, which also fixes the respawn luck).

## Do not change
Hit feel, damage, the Bonker, the other arenas, the Gold Rush and Hill rules.

## Done when
- [ ] Test: the Gauntlet's checkpoints load in order, each one is on ground reachable from the start, and the track is
      longer than 6000 px along the checkpoints
- [ ] Test: a racer who dies respawns at their last cleared checkpoint (or the start before the first one)
- [ ] The `iso_level`, `friendslop` and `pvp` test suites pass
- [ ] A headless bot race on the Gauntlet ends with a winner before the clock runs out
- [ ] Screenshots of at least 3 sections in a real match

## Agent may decide
The exact layout, the section order and widths, the decoration, the number of checkpoints, the time limit.

## Stop and ask me if
The level format or WorldMap has to be restructured to support a long track.
