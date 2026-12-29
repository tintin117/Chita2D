# Friendslop | Why fight before the last minute?

The goal is to be the last player alive. The reason to play again is to try a different way to beat a friend who outplayed you. These are design hypotheses for the Steam prototype.

| Players | Opening | Midgame | Final minute and rematch | Risk to watch |
|---|---|---|---|---|
| Primary • friends in a mixed-skill lobby | Clear a guard with Bonk and Hook | Take a bounty, contest the Golden Bonk, steal it from the carrier | Settle a rivalry in the ring, try a counter next match | One friend wins every camp |
| Secondary • solo players and build experimenters | Learn one weapon against bots | Try a new RMB, passive and ultimate | Learn which tools work in a small ring | Too many unfamiliar choices to compare |
| Protected • new or less aggressive players | Choose at your own pace | Damaging a camp enemy earns credit even when someone else finishes it | Retain gear through ordinary deaths | Being eliminated early in the last minute means waiting |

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
- Each equipped item is unique across the lobby, except starting Bonk and Hook. Death retains the claim. Swapping releases it. Golden Bonk temporarily covers the weapon and preserves its claim. The host awards contested cards to the first valid request. A taken card gives a free redraw. The last player in a crowded lobby may have fewer than three available weapons.
- Choose with 1–3 or D-pad left, up and right. Use 4 or D-pad down to keep the current kit. First KO can fill a missing skill slot. Ending a three-kill streak or beating someone at least three total levels ahead gives a reward. One reward maximum per KO. Final life closes all offers.
- Each clear rewards everyone who damaged any group member once. The last hit on Boss Bonker earns a second choice. The boss arrives at 90 seconds with 180 base HP plus 65 per player. Anyone can grab the three-use Golden Bonk, including after its carrier dies.
- At 150 seconds all guards and any surviving boss leave. The ring shrinks from 1,180 to 580 px over 30 seconds. At 180 seconds pending picks close and downed players respawn once. The ring closes to zero over the final minute. Last alive wins, with remaining HP then kills breaking timeout ties.

## Camps and levels

The host rolls a group on spawn. Existing groups keep their stats until cleared. The next group arrives after 20 / 17 / 16 seconds in a 2 / 4 / 8 player lobby.

| Spawn time | Guard HP | Group total |
|---|---|---|
| 0–29 s | 9, 9, 9 | 27 |
| 30–59 s | 22, 9, 9 | 40 |
| 60–89 s | 18, 18, 18 | 54 |
| 90–149 s | 45, 10, 10 | 65 |

Each level above one reduces basic attack interval by 7.5% of base, secondary cooldown by 10% of base or ultimate cost by 10% of base. Swaps and upgrades preserve ultimate charge fraction. Golden Bonk is exempt. Passive effects vary individually, for example Vampire heals 15%, 17.5% or 20%. Level three also unlocks the unique effect on the gold Evolve card. When any slot is level two, a full build always gets at least one evolution option. Swapping at level three immediately uses the new item's evolution.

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
