# Casual Friday-night critic (role-play: 24, Discord group of 4-5, not a fighting-game person)

## 1. Our night

We launched it and everyone was the same Bonker, which was honestly great. No hero-pick fight, no "Dave mains the busted one". Friendslop rained drops every 4.5 s and the first 3 minutes were loud. Then:

- **Slop Race, round 1.** It's not a race, it's "walk to the next yellow circle". The gates are random open points 450-1000 px apart on the same flat arena (`build_course`, `_safe_spot` actively keeps them *away* from water and cover). Nothing on the way can hurt me except my friends. The sweaty one bonks the leader, takes gate 3, and I'm just walking. The first gate sits on the centre spawn, so all 4 of us start in one pile and he farms it. Dying costs nothing in gates, so knocking someone back barely matters. Someone asked "wait, is there a track?" No, there isn't.
- **Gold Rush** was the best one. Coins in clumps, dying drops half (`on_fragged`), coins that fall in the water are gone. The "SPLASH!" banner when someone drowns with 12 gold had real screaming potential. But it's still the guy who wins fights winning the gold. If I'm bad, I lose coins every time I go near him.
- **King of the Hill.** "Stand ALONE in the ring" (`inside.size() == 1`). With 5 of us it's never just one, so nobody scores, then the sweaty guy clears the ring and ticks to 30. That's a 1v4 fighting test.
- All three happen on the same arena with the same palms, pools and bridges (shots look the same). Round 4, my friend said "we've already seen this map" and alt-tabbed to Peak. Exactly the "nothing to explore" note from testers.

The rule that kills it for me: every mode's real goal is "win the fight near the objective". If I can't fight, I can't win any of them.

## 2. Moments that would make us scream

- The bridge to the centre circle **collapses under whoever is leading**. The whole lobby yells "GO GO GO" while he runs.
- A **geyser** (it already exists in `terrain.gd`, a 1.2 s rumble then a launch) right next to the last race gate. You're one gate from winning and it fires you into the pool.
- **Hook your friend into the water** in Gold Rush while he's carrying 20 gold. Total silence, then laughter.
- **Chicken curse lands on the leader.** The chicken leader is still running the race.
- Someone grabs Gatling and accidentally pushes *everyone*, themselves included, off the edge.
- **Betrayal:** two of us team up to drown the leader, and on the final gate I bonk my "ally" in.

## 3. Top 5 wishes (ranked)

1. **A real obstacle race, Dota custom-map style.** A one-way course from start to finish that's built by hand, not 8 random gates. Spinning logs, rolling boulders, flame jets on a timer, quicksand belts (`sand` already exists), geyser launchers, narrow bridges that fall, and fake shortcuts that are traps. Checkpoints, so falling sets you back a few seconds but you're not out of the game. The traps should do 80% of the killing and my friends 20%. Then a bad player like me can still win by timing jumps, not by fighting.
2. **Rubber-banding we can laugh at.** Last place gets the nasty drops (meteor, rocket, chicken curse to throw), and the leader glows and can't pick up anything. The code already has `CATCHUP_TIER_GAIN`, so please make it loud and obvious.
3. **A new map or a twist every round.** A party playlist: race, then gold, then hill, each on a different map, plus a random modifier ("low gravity", "everyone is a giant", "lava floor rises"). Like Fall Guys.
4. **Points for chaos, not just for winning.** Party Animals-style awards after each round, plus a running "party score" across 5 rounds, so 2nd place in three rounds can still beat the guy who won one. You already have Hoarder and Chatterbox awards. Make them worth points.
5. **Fix Hill for groups.** Score goes to whoever holds the most time in the ring, or the ring splits into 2-3 small rings. Then there's a reason to team up for a moment and betray each other later.

## 4. I'd quit right away if

- The same person wins every mode because every mode is secretly a fistfight.
- I spend a whole round dead or stunned, with nothing to do while I wait.
- It's round 3 and it's still the same map and same layout.
- There's a hidden-knowledge wall: 40 drop types, "P" and "U" badges, and I don't know what anything does.
- Matches drag. 2.5-3 min rounds with a fake "LAST GATE!" ending are fine, but anything with no end in sight is not.
- I fall into the water and can't tell whether it was my fault or lag.
