# Player-critic pass on the rebuilt Slop Race (2026-12-17, after T-001..T-005)

A fresh critic agent (party-game player view) read the night's tasks, code and screenshots.

Verdict: probably one more night, but not a regular yet. The first 30 s of each heat are a real party race. After CP2
the pack spreads out, traps cannot hurt a clean runner, and half the lobby scores 0 every heat.

Moments that will make people shout:
1. The Geyser Causeway: eight players squeeze onto one plank between rolling geysers and sinking planks.
2. "X FINISHED! 15 s for the rest" on the Final Road: a panic, with the sweeper and the Sand Cut's sinking patch.
3. "SWAP!" on a checkpoint plaza.

Top problems, ranked, with the critic's fixes:
1. A death costs a random and often huge amount of time. There are only 5 checkpoints over about 12,000 px, and the
   last leg is about 3,800 px; a ring-out there is a certain DNF. Fix: a checkpoint every 1,000–1,200 px and a 1.5 s
   race respawn.
2. Every racer who doesn't finish gets the same 0, so fighting for 5th is pointless. Fix: when the countdown ends, rank
   the unfinished racers by progress and give them the remaining placement points. Make the grace "until half the
   field is in, plus 10 s". Cap each heat instead of the 480 s match clock. Break ties the same way on the card and
   the results screen.
3. Traps can't touch a clean runner: knock_guard cancels any push toward water unless you are Off-Balance, and traps
   add no Stagger. Fix: every sweeper, geyser and spirit-bomb hit adds +1 Stagger.
4. Spirits let the heat winner grief and kingmake: up to 7 spirits can bomb the last racers every 3 s. Fix: bombs per
   heat equal your finishing place (1st gets 1), and a racer can't be bombed again within 2 s. No +1 point for
   spirit ring-outs.
5. The route choices are fake and the start never changes: the Island Hop saves 2 s, and the Sand Cut is worse than
   the loop. Fix: make each shortcut worth 4–6 s with its risk kept. Seat the start grid by reverse points.
Also: the Swap Hook does not swap checkpoint counts, so you can be left needing to walk back.

Ideas it ranked: progress along the route, then the place HUD, then the heat twists, then spirit polish, then the
Hill and Gold fixes. Missing ideas it added: trap plates the back of the pack can trigger early, and a bounty on the
points leader (+2 for a ring-out).
