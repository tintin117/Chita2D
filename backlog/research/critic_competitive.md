# Competitive critic: Friendslop and the trap race (2026-12-17)

Voice: party-brawler streamer (Stick Fight, Boomerang Fu, Rivals, Pudge Wars, Overthrow). I want clips where the better player wins the chaos.

## 1. Skill now vs noise now

**Real skill (keep it):**
- **Off-Balance ring-outs.** 3 hits give Stagger (`STAGGER_MAX`), which decays in 3.5 s. Below 3, `knock_guard` stops you at the shore. At 3, the next 350+ px/s knock is a Launch (×1.35). The best rule in the game.
- **Hook**: 460 px skillshot, 0.7 s stun, blocked by rocks, slipped by a dash. Pudge Wars in miniature.
- **Scarce dash** (2 charges, 2.5 s). Dodge a hook or cross ground: a real choice.
- **Bonk string**: finisher ×1.9, lunge 250. It commits you, so it can be punished.
- **Geysers**: a fixed 8 s cycle with a 1.2 s warning. The only trap you can learn.

**Noise (fix it):**
- **Slop Race has nothing to learn.** `build_course` rolls new gates every match, and `_safe_spot` keeps them away from water and cover. It dodges the only interesting terrain. You follow a beam, which is exactly the "just an arena" feedback.
- **Respawn lottery.** `_pick_spawn` uses the spawn farthest from opponents, so dying can drop you next to your next gate.
- **Catch-up counts kills, not progress.** `_host_drop` uses `catchup(_living_kills())`. A racer who is last on gates gets no help if he has a kill.
- **Drop lottery** every 6 s, anywhere. A Gatling (60 shots) or Rocket (38 dmg) decides more than the bonking does.
- **Hill** hops randomly (≥600 px, every 20 s). Whoever stands closest wins the reset.

## 2. A trap race that is funny and has outplays

One handmade track per arena, the same every match: route knowledge is the skill. You respawn at your last checkpoint.

1. **Geyser Lanes (start).** 6 geysers on staggered `phase`s, so a safe line always exists. Casuals all get popped. Outplay: hooking a rival onto a geyser 1.1 s into its warning.
2. **The Plank (chokepoint).** A bridge one player wide over water, and a dry detour 40% longer. `knock_guard` keeps you safe under 3 pips, so the holder must stack hits. Outplay: holding the bridge, or dashing through a 2-pip holder.
3. **Sweeper Ring.** A rotating arm on a fixed period. It knocks at Launch speed and adds 1 Stagger. Outplay: trailing behind the arm, or bonking someone into it.
4. **Quicksand Shortcut.** Sand (`SAND_SLOW` 0.55) cuts the corner. Two dashes (240 px each) clear it, but you reach the next section dashless.
5. **Hook Canal.** Two lanes split by water, with rocks shading one bank. Someone in the open lane can be hooked back across the canal.
6. **Fire Run (finish).** A fire floor with a narrow stone strip and one last geyser.

**Trap plates:** a plate before each section fires its trap early, with a 10 s cooldown and a telegraph everyone sees. Anyone can use one; in practice the players behind do.

## 3. Comeback and leader target, not rigged

Rule: every edge is visible, explained once, and tied to track position, never to hidden dice.
- **Catch-up by position.** In minigames, feed `catchup()` from `_score`, not `_kills`.
- **Item crates at fixed spots**, random contents. The tier rises with how far you trail the leader (`CATCHUP_TIER_GAIN` already exists). Remove Gatling and Meteor from the race table. Keep the knock tools: Hammer, Boomerang, Bomb Launcher, Frost Gun.
- **Leader target.** The leader carries the crown beam, and ringing them out pays +1 point. Plates sit behind the leader by construction.
- **Checkpoint respawn after 1.5 s**, not 3 s and not a random spawn. Death costs time, never position.
- **3 heats**, points 10/8/6/5/4/3/2/1. A 15 s countdown starts when the first player finishes, so all 8 place. +1 per ring-out, and the final heat pays double. All announced in the lobby.

## 4. Top 5 changes, ranked

1. **A fixed handmade track with checkpoint respawn.** Gates become Marker2Ds in the level scene instead of `build_course`, and `respawn_point` returns the last gate passed. *Clip: chat's first-timer eats every geyser while the streamer threads them on timing.*
2. **The Plank chokepoint.** One narrow bridge plus a slower detour, so the Off-Balance rule decides it. *Clip: a 3-pip juggle on the plank, a Launch, "SPLASH!", then the holder gets dashed through and splashed.*
3. **Trap plates.** A fixed cooldown, glowing in the user's colour, with the fall credited through the existing `LAST_HIT_WINDOW`. *Clip: last place times the sweeper onto the leader at the final checkpoint.*
4. **Heats, placement points, the finish countdown, the ring-out bonus, and catch-up by position.** *Clip: 4th place rings out the leader twice in heat 3 and wins on points.*
5. **The Quicksand Shortcut and the Hook Canal.** Route choices that spend your dash and expose you to hooks. *Clip: a double-dash through the sand, then a cross-canal hook yanks you back.*

Skipped: new weapons and new hazard types. Geyser, sand and fire already exist; the sweeper and the plate are the only new pieces.
