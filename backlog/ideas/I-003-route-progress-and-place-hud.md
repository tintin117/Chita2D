# I-003 Progress along the route, and your place on screen

Why: progress is measured along straight lines between checkpoints. On the Long Way bend that puts a racer at the
tip "behind" one who is really behind them, so a Swap Hook can move you backward and catch-up drops pick the wrong
racer. Nobody can see places either: the minimap covers only the start.
Depends on: T-004

## Change
- Distance along the bot nav route between checkpoints, sampled once per map.
- The Swap Hook swaps checkpoint counts too.
- HUD: "3rd / 8" with a pop when it changes, and a top strip of the track with a dot per racer.

## Done when
- [ ] Test: progress only grows walking the route, and the Long Way tip is ahead of a racer 300 px behind
- [ ] Test: a swap also swaps gates
- [ ] Screenshot of the place HUD in an 8-player race
