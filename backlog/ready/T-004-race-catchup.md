# T-004 Race catch-up: drops by position and the Swap Hook

Why: catch-up today follows kills (`catchup(_living_kills())`), not race position, so the last racer gets no help.
Mario Kart and SpeedRunners give the back of the pack the strong items (research #5 and #6, competitive critic).
Depends on: T-001

## Now
Drops fall anywhere, rolled by the kill gap. Epic weapons can decide a race from anywhere.

## Change
- In a race, drops fall on the track a little ahead of the racers who are behind. The further back you are, the better
  the roll.
- A new race-only pickup, the **Swap Hook**. Your next RMB hook, if it lands on a racer who is ahead of you, swaps
  places with them. It is only rolled for racers in the back half.
- The weapons that win from range on any map (the epic ones) stay out of the race table.

## Do not change
Classic and Friendslop drop tables.

## Done when
- [ ] Test: the race catch-up picks the racer furthest behind by checkpoints and distance, not by kills
- [ ] Test: the Swap Hook swaps two players' positions, and only when the target is ahead
- [ ] Test: the race table holds no epic weapon
- [ ] Screenshot of a Swap Hook swap or the pickup on the track

## Agent may decide
Exact weights, the pickup's look, how far ahead drops fall.

## Stop and ask me if
The hook has to be rewritten to support the swap.
