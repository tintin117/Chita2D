# T-003 Race heats with placement points

Why: one fall should not end your night. Dota Run plays first to 30 points over several runs, and Fall Guys plays
episodes. The reviewer ranks "no session spine" as the biggest problem.
Depends on: T-001

## Now
A race ends the match when the first racer finishes. Everyone else gets nothing.

## Change
- A race is 3 heats. When the first racer finishes a heat, a 15 s countdown starts for the rest. The heat ends when
  everyone has finished or the countdown runs out.
- Placement points: 10, 8, 6, 5, 4, 3, 2, 1; a racer who did not finish gets 0. The final heat is worth double.
- Between heats there is a short standings card. Then everyone goes back to the start, and the next heat counts down.
- The match winner has the most points after the last heat.

## Do not change
The track, the traps, hit feel.

## Done when
- [ ] Test: placement points come out as specified (including double points in the final heat and 0 for not finishing)
- [ ] Test: the heat ends 15 s after the first finish or when all have finished
- [ ] A headless bot race plays 3 heats and names a points winner
- [ ] Screenshot of the standings card between heats

## Agent may decide
Card layout, timings between heats, the number of heats (3 to 4).

## Stop and ask me if
Resetting players between heats needs changes to the netcode model.

## Night log (2026-12-17)
- Review 1: PASS. Points 10/8/6/5/4/3, double in the final, DNF 0. The heat ends exactly 15.000 s after the first finish,
  or in the same frame the last racer finishes. Bot races play 3 heats: Gauntlet in about 293 s, Four Quarters in 210 s.
- Fixed after review: a finished racer who left the match counted as "everyone is in" and cut the heat short.
  A test covers it now.
- Choices made: 3 heats; 5 s standings card, then the usual 3-2-1; the race clock is 480 s (it keeps running
  through the cards); the HUD goal line says "Heat N of 3". In a race, `_score` holds points and `Minigame.gates`
  holds the progress in the heat.
- Known: ties are broken by this heat's points on the card, but by kills on the results screen. If the clock runs out
  mid-heat, that heat is not scored (the leader by points wins).
- Screenshots: backlog/reports/img/t003_card.jpg, t003_heat2.jpg
