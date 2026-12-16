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
