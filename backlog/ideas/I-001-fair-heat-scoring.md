# I-001 Fair heat scoring: more checkpoints, a faster respawn, points for every place

Why: the critic's top two problems. With 5 checkpoints over 12,000 px, one death on the last leg (about 3,800 px) is
a certain DNF. And every racer who doesn't finish gets 0, so half the lobby plays for nothing.
Depends on: T-001, T-003

## Change
- Gauntlet: 10–12 checkpoints, one every 1,000–1,200 px (regenerate with build_gauntlet.gd).
- Race respawn 1.5 s instead of 3 s.
- When the countdown ends, racers who haven't finished are ranked by progress and get the remaining placement points.
  "DNF" means only that they got no finish bonus.
- Grace: until half the field is in, plus 10 s (at least 15 s). A per-heat time cap replaces the 480 s match clock.
- Ties are broken the same way on the card and the results screen.

## Done when
- [ ] Test: unfinished racers get places by progress
- [ ] Test: the grace waits for half the field
- [ ] A headless 8-bot race where most racers score something every heat
