# Friendslop | Why fight before the last minute?

The goal is the highest score. Creeps build your kit and players build your score, so every moment asks which one to chase. The reason to play again is to try a different way to beat a friend who outplayed you. These are design hypotheses for the Steam prototype.

| Players | Opening | Midgame | Final minute and rematch | Risk to watch |
|---|---|---|---|---|
| Primary • friends in a mixed-skill lobby | Clear a guard with Bonk and Hook | Take a bounty, contest the Golden Bonk, steal it from the carrier | Settle a rivalry in the ring, try a counter next match | One friend wins every camp |
| Secondary • solo players and build experimenters | Learn one weapon against bots | Try a new RMB, passive and ultimate | Learn which tools work in a small ring | Too many unfamiliar choices to compare |
| Protected • new or less aggressive players | Choose at your own pace | The top damage dealer on a camp gets its reward orb alone for 1.5 seconds, even when someone else finishes it | Retain gear through ordinary deaths | Being eliminated early in the last minute means waiting |

## Four Quarters baseline

Use four players on Four Quarters to judge pacing. At 265 px/s, a 320 px approach takes 1.21 seconds to walk from spawn to camp center. Attack range, guard movement and Hook shorten time to first hit.

| Opening measure | Previous | Current |
|---|---|---|
| Walk to nearest camp from the first four seats, in slot order | 426 / 876 / 639 / 202 px | 320 / 320 / 320 / 320 px |
| Players starting within guard aggro | 1 of 4 | 0 of 4 |
| First decision | Random weapon hand at FIGHT | Attack the nearest guard or contest another player |
| Four-player boss HP | 700 | 440 |
| Safe radius at final life | 967 px | 580 px |

The first two seats are west and east. The next two approach the north and south guards diagonally so the targets clear the HUD. Seats five through eight each share one opening camp at the same walking distance. This measures access to the first reward. The center is closer to the north and south camps, so track which lanes reach the boss first. Other arenas retain their own starting markers and original camp offsets.

## Round flow

- Start with Bonk and Hook. Damage a guard to earn credit on its death. Each camp shows your next reward. The first clear offers a weapon. Later clears fill passive, then ultimate. Choosing Keep on the weapon hand lets you build around Bonk.
- Every weapon, secondary, passive and ultimate has three levels. Pips show current level. Gold cards offer upgrades and a gold border marks level three. Ranks stay with the slot on swap and reset each match. A full kit gets two upgrade choices and one swap when at least two slots can advance. North and south offer weapon or secondary swaps, west offers passives and east offers ultimates. At maximum level all choices are swaps.
- Each equipped item is unique across the lobby, except starting Bonk and Hook. Death retains the claim. Swapping discards it: the lobby shares one deck, and a taken item never comes back. Each slot has players + 1 level cards for the whole lobby, and upgrade cards show how many remain. Golden Bonk temporarily covers the weapon and preserves its claim. The host awards contested cards to the first valid request. A taken card gives a free redraw. The last player in a crowded lobby may have fewer than three available weapons.
- Choose with 1–3 or D-pad left, up and right. Use 4 or D-pad down to keep the current kit. KOs pay score and a heal, never a card. Cards come only from camps and the boss. Final life closes all offers.
- Each camp clear drops one reward orb. Whoever dealt the most damage to the group can take it alone for 1.5 seconds, then anyone can grab it and steal the pick. The orb's reward follows the grabber's next slot. Boss Bonker arrives at 75 seconds with 180 base HP plus 65 per player. It rewards everyone who dealt at least 15% of its HP, and its top damage dealer wears the Crown. A KO before final life steals the Crown. In final life its wearer gets 40 more shield and 10 seconds of immunity to the ring. Anyone can grab the three-use Golden Bonk, including after its carrier dies.
- A KO before final life heals the killer 38 HP and erases the victim's damage credit on every camp. A final-life KO heals the killer 15% (16 HP). Final life starts with a shield of 4 per KO before the ring, up to 40. It lasts the whole final life and also absorbs ring damage. Self-KOs and ring deaths pay nothing.
- At 150 seconds all guards and any surviving boss leave. The ring shrinks from 1,180 to 580 px over 15 seconds, and a death in this window respawns at half health. At 165 seconds pending picks close, downed players respawn once at 55 HP and survivors below 55 HP are raised to 55. The ring closes to zero over the final minute, ending at 225 seconds. The highest score wins: 3 per KO, 2 for ending a three-kill streak, 3 for wearing the Crown at the end and 5 for surviving final life. Kills, then remaining HP, break ties.

## Fight incentive tuning

These numbers are modeled from the rules. No bot or human run has measured them yet.

| Problem | Calculation | Change |
|---|---|---|
| Winning a duel left the winner worse off than the loser | Two Bonkers trade about 22 damage per second. The winner of an even duel keeps about 30% of 110 HP, around 33. The loser returns in 3 seconds at 110. There is no passive regeneration | A KO heals 35% of maximum HP, 38 for Bonker. The winner sits near 71 HP. Each even duel still costs about 39 net, so a streak wears down |
| Dying just before final life was a free full heal | Downed players revived at 110 HP. Survivors kept their damage. The ring burns 10 per second, so a self-KO was easy | Deaths from 150 seconds respawn at 50%. Final life raises survivors to the same 55 HP floor. Dying never beats surviving |
| 150 to 180 seconds had nothing to win | Camps leave at 150. The farthest start is 1,040 px from center, 460 px outside the final-life ring, which takes 1.7 seconds at 265 px/s | Final life starts at 165. The ring edge moves at 40 px/s. The match ends at 225 seconds and build time is unchanged |

Camps are limited by supply. Four camps on a 28-second reset drop about eight orbs a minute for four players, one per clear, so a fight near an orb decides who gets the pick. The KO heal targets that health cost. It grants no levels, so a strong player gains no permanent lead from kills.

Check in play: KOs per player before 150 seconds, deaths between 150 and 165 seconds, and whether a Vampire build with the KO heal can chain fights without dropping.

## Match events

The host rolls one event at FIGHT and the FIGHT card names it. The rules live in scripts/match_event.gd.

| Event | Effect in Friendslop |
|---|---|
| Blademail | 30% of every hit's damage returns to the attacker |
| Meteor Shower | A meteor falls inside the ring every 20 seconds, with a 2-second warning |
| Fog | You see only what is near you. No radar, name tags or arrows |
| Double Drop | Each camp clear drops a second orb on the far side, open to anyone |

The match log records the event and the Crown's final wearer.

## Session items, match log and rematch

A lobby session draws from one seeded item set. The seed is rolled once and kept until the lobby is left, so friends learn the set and can name a counter for the rematch. The lobby and practice screens list the set before the match.

| Lobby | Weapons | Passives | Ultimates | RMB | Total, plus Hook |
|---|---|---|---|---|---|
| 4 | 6 | 6 | 7 | 7 | 26 |
| 8 | 9 | 10 | 11 | 11 | 41 |

Each slot holds players + 2 weapons and passives, and players + 3 ultimates and RMB skills. With every rival equipped, the last drafter still sees at least two free cards. A larger lobby extends the same set.

- The results screen lists each player's final kit. A knocked-out player also sees who landed the last hit and that player's kit. The individual skill that landed it is not tracked.
- The host's main results button starts a rematch with the same lobby. Lobby returns to the settings.
- Whoever fell first in final life opens the next match with a weapon choice. That is one reward ahead of the lobby, about one camp clear.
- The host appends one JSON line per match to `user://friendslop_matches.jsonl`. It records the seed, arena, game speed, length, winner, each player's final kit and levels, every hand with the pick, and every KO with its time.

## Camps and levels

The host rolls a group on spawn. Existing groups keep their stats until cleared. The next group arrives after 30 / 28 / 24 seconds in a 2 / 4 / 8 player lobby.

| Spawn time | Guard HP | Group total |
|---|---|---|
| 0–29 s | 9, 9, 9 | 27 |
| 30–59 s | 22, 9, 9 | 40 |
| 60–89 s | 18, 18, 18 | 54 |
| 90–149 s | 45, 10, 10 | 65 |

Each level above one reduces basic attack interval by 15% of base, secondary cooldown by 16% of base or ultimate cost by 15% of base. Swaps and upgrades preserve ultimate charge fraction. Golden Bonk is exempt. Passive effects vary individually, for example Vampire heals 15%, 20% or 25%. Level three also unlocks the unique effect on the gold Evolve card. When any slot is level two, a full build always gets at least one evolution option. Swapping at level three immediately uses the new item's evolution.

## Evolution tuning

The complete card text lives in scripts/camp_evolution.gd. All 62 catalog items and the starting Bonk have unique triggers. Golden Bonk keeps its three-use rule and temporarily replaces the basic evolution.

- Extra hits have separate damage budgets. The side Boomerang deals 4 on each pass. Hammer quakes deal 6 every other swing. The third Bonk sends a 6-damage wave, which cannot refund the Tide Breaker timer.
- Vampire stores up to 8 shield at full health. Poison heals at most 2 per pulse regardless of crowd size. Frost Gun freezes for 0.32 seconds on every fourth bolt, subject to the usual control immunity.
- Twin Hook shares caught targets across both chains. Cinder Burst leaves a safe inner area during its delayed outer blast. The Stillwake implosion uses the same 2:1 ground projection as the time field.

| Lobby | Players with an evolution at 125 s before / after | Tuned finish |
|---|---|---|
| 4 | 2/4 → 4/4 | 3m 09s |
| 8 | 7/8 → 8/8 | 3m 25s |

One accelerated bot round per size on each build. Picks and fights differ across runs. These measure access to evolutions and match duration. They cannot establish individual win rates. During human tests, record the first evolution time, whether the player can name what changed, and which effects feel difficult to dodge.

Use --evolve after the Godot user-argument separator with tests/_friendslop_smoke.gd for focused checks. Combine --evolve --capture in a graphics-enabled run to capture the choice, split shot and ring finisher.

## Earlier pacing check before unique evolutions

One accelerated round per lobby size before and after tuning on Four Quarters. Shared credit made the 11-second reset in eight-player games generous, so the minimum is now 16 seconds. The adjusted build also spreads idle guards, staggers their first attacks and gives bots a slightly wider search radius for upgrade camps.

| Lobby | Mean upgrades at 125 s before / after | At 145 s before / after | Tuned finish |
|---|---|---|---|
| 4 | 2.75 / 3.50 | 4.25 / 5.75 | 3m 25s |
| 8 | 5.13 / 3.75 | 6.00 / 5.63 | 3m 27s |

Both adjusted lobbies filled every player's four slots by the 65-second sample. One of four and two of eight had every slot maxed by 145 seconds. Different random rolls and small samples limit comparisons. Check whether a human player prefers upgrading to switching, especially when trying to change Hook, and whether late drafters feel locked out.

## Weapon tuning

Bonker has 110 HP and a 7-damage, 0.3-second basic before the combo finisher and recovery. The permanent weapon table lives in scripts/friendslop.gd. Hammer gets 19 per 0.8 seconds for melee risk. A double hit with Boomerang now deals 24 per 1.1 seconds. Rocket deals 23 every 1.75 seconds with long range and splash. Gatling fires every 0.28 seconds to limit on-hit procs. Meteor fires more often at 14 per impact. These are tuning hypotheses. Compare damage actually landed, status uptime and clear times by weapon.

Run tests/_friendslop_smoke.gd with Godot headless and the user argument --bots for a full accelerated bot round. Use --catalog for cast coverage. Run with graphics enabled and --capture for opening and reward screenshots in the Windows temp folder.

## First playtest

Run three matches with the same four friends on Four Quarters. Rotate starting seats between matches. Observe before asking questions.

1. By 90 seconds, did at least three players earn a skill? Who still lacks an ultimate at 150 seconds?
2. Did anyone deliberately challenge the Wanted player, steal the hammer or interrupt a camp clear? Ask what made the risk worth it.
3. Record the offers shown and accepted, final loadouts, first elimination time and winner. Separate popularity from availability. A skill rarely offered cannot be judged from pick count alone.
4. After results, ask what each player would try next. An unsolicited rematch with a named counter is stronger evidence than a high kill count.

If passive hiding wins consistently, test moving one camp closer to center before increasing kill rewards. If the same build dominates, isolate its attack interval, control duration or charge cost and retest one change at a time.
