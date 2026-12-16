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

## Night log (2026-12-17)
- Review 1: PASS. Through real hook throws: caster ahead keeps a normal hook, caster behind swaps. The flag clears on
  every peer and the swap does no damage. Bots picked up Swap Hooks and used them by chance. The Classic and Friendslop
  tables and the mystery box outside a race are unchanged.
- Fixed after review: no swap when either racer is over water; `_swap_req` only takes a request from the peer whose
  racer has just been swapped next to the caster; a Swap Hook is lost on death like a weapon; drops never land on
  sinking patches; a drop with no dry spot on the straight line ahead falls near its target, not anywhere.
- Choices made: race drops fall 300–650 px ahead along the course, for a racer picked at random, weighted by how far
  behind they are. The roll gets better with distance behind (full at 3000 px). The race table drops epic weapons and
  ults; giant, chicken and potato stay. A race mystery box holds no guns at all.
- Known: progress is measured along straight lines between checkpoints, so on the Long Way bulge (CP3 to CP4) the
  order can invert and a Swap Hook can move its holder backward. Fixing that means measuring progress along the bot nav
  path. Pickups last across heats, so a front runner can grab a leftover Swap Hook.
- Screenshots: backlog/reports/img/t004_swap.jpg (t004_pickup.jpg shows a race drop ahead of the pack)
