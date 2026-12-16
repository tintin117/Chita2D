# Pace and hit feel: Chita next to Wizard of Legend (2026-12-15)

The problem: attacks and skills feel too fast, and upgrades are hard to notice.

## Measured from footage (60 fps YouTube video, frame-stepped in the browser)
Wind Slash (the starting basic arcana) on a training dummy, from [the all-arcana video](https://www.youtube.com/watch?v=cDyS1-SM2zc) at 0:20,
and dungeon fights from [a no-commentary run](https://www.youtube.com/watch?v=5lbIBHdQ8JU) at 5:18–5:22:
- **The basic attack is not slow.** Hits land 0.17–0.23 s apart, three to a combo (about 0.45 s), then about 0.4 s of
  rest before the next string. The rhythm is *tap-tap-tap, pause*. Chita's Bonk is an even 0.4 s drumbeat with no pause.
- **No freeze on basic hits.** The whole frame changes every frame through the combo, and the player's 20 fps animation
  keeps its beat. WoL does not stop the game or the attacker on a light hit.
- **What it does instead:** the target becomes a **solid white silhouette for 6 frames (0.1 s)**. A white spark with a
  speed streak marks each swing, and the next hit re-lights the silhouette. Chita's flash multiplies the sprite's
  colour by 2, so it brightens instead of going white, and it is skipped while a creep winds up.
- **Damage numbers are big, chunky pixel digits** that stack upward over the target and stay for about a second. A crit
  is red on a red splat star. A shatter or kill is a white burst covering the whole enemy.
- **The player plants during a swing**, with a small step toward the target. They don't walk around while swinging.
- Not measured: knockback distances, because dummies don't move and the dungeon clip shows frozen enemies.

## How Wizard of Legend (2018) builds its feel
Rules and reviews, read alongside the footage above.
- **Its spells come in tiers.** Basic arcana have no cooldown and are weak and fast. Standard arcana have cooldowns of
  about 4–8 s and hit hardest. Dash arcana have their own cooldown, but the dash itself is always available. The
  signature charges from damage you deal, and a full charge both empowers it and resets its cooldown. Every class of
  move has its own job and its own rhythm.
- **Attacks commit you.** A basic combo plants you or lunges you a step forward, and the third hit is the heavy finisher.
  You don't stroll around while swinging. Dashing out is the release.
- **Hits are heavy.** Enemies flash, freeze for a beat, get knocked back, and their attack is interrupted. Hard hits shake the camera and slam enemies into walls.
  Reviews single out how meaty contact feels, without overdoing it.
- **Enemies telegraph.** Wind-ups are slow and readable, so a fight reads as dash in, combo, dash out.
- **Progress is visible.** Upgrades are mostly new spells or empowered ones that look different (bigger, new effect).
  Plain stat bumps matter much less.
- Typical numbers for hit freeze across action games: about 0.035–0.05 s for a light hit and 0.09–0.15 s for a finisher.
  One or two frames feels like a glancing hit.

## What Chita does today (measured in code)
| | Chita now | Effect |
|---|---|---|
| Bonk | 9 dmg every 0.4 s | many small numbers |
| Moving while attacking | 90% speed (`ATTACK_MOVE 0.9`) | you never commit, so hits feel light |
| Swing lock | 0.3 s max | |
| Skill cooldowns | 5–11 s | fine, about the same as WoL standard arcana |
| Bag weapons firing by themselves | weapon cd × 1.5: gatling every 0.23 s, slingshot every 0.6 s | a constant stream of hits that drowns out your own |
| Grunt / archer HP | 40 / 25 | 5 Bonks to kill a grunt, so +35% damage only takes off one hit |
| Freeze on hit | sprite-only, **players only** (0.05 / 0.09 / 0.14 s) | creeps never freeze; the whole-game `hit_stop()` exists but is never called |
| Creep hit reaction | white flash (skipped during a wind-up), about 24 px push | a hit never interrupts a creep's attack |
| Creep kill | killed as an ordinary hit: no kill ring, kill freeze or kick | kills don't land |
| Upgrade | +35% dmg, −10% cd, numbers only | nothing on screen changes |

## Plan (each number is a knob to tune)
The footage changes the diagnosis: the issue is **rhythm and readability**, not raw speed.

**A. Rhythm, not slowness**
1. Bonk becomes a string: hits 0.2 s apart, three per string, then a 0.45 s rest. The third hit is the finisher
   (×1.6, knocks back). Average DPS stays about the same, but you can feel the beat.
2. Plant while swinging: `ATTACK_MOVE` 0.9 → 0.35, plus a small step toward the target on each hit.
3. Calm the bag: `AUTO_CD` 1.5 → 2.5, and nothing fires by itself more often than every 0.8 s, so your own hits stand out.
4. Creep HP ×1.5, so a level-up visibly saves hits.

**B. Hits that read**
5. Hit flash becomes a **solid white silhouette for 0.1 s** (a flash shader instead of `modulate` ×2), on creeps and
   players, including during wind-ups.
6. A white spark with a speed streak along each hit's direction (`ImpactFx.sparks` already exists; add the streak).
7. No game-wide freeze on normal hits, matching WoL. Keep the small sprite freeze only for finishers and kills, and
   give creep kills the full kill effect (ring, burst).
8. Chunky damage numbers that stack upward and stay about 1 s. Finishers and crits are red on a splat.

**C. Upgrades you can see**
9. Each level makes a skill's effect bigger (+15%) and moves its tint from white to gold to purple.
10. Damage numbers grow and change colour with the level that dealt them. A hit boosted by a gift shows gold.
11. Shop cards say what the next level buys, in hits: "Grunt: 5 hits → 4".

## Built (2026-12-16)
- A: Bonk 7 dmg every 0.3 s, finisher ×1.9 with the longer recovery (0.45 s) and a small step each swing (`lunge` 250).
  Melee heroes move at 40% while swinging (`ATTACK_MOVE_MELEE`). Bag items: `AUTO_CD` 2.5 and one at a time, at most
  every 0.8 s (`AUTO_GAP`). Draft creeps have ×1.5 HP (`CREEP_HP_BASE`).
- B: `ImpactFx.flash_white` (solid white for 0.07 s, then a 0.05 s fade, shader `scripts/flash_white.gdshader`) on
  every landed hit, including during creep wind-ups. It skips the Chaos Lord and the Knight, whose sprites already use
  shaders. `ImpactFx.streak` on every impact. Light hits no longer freeze the hitter. Creep kills take the kill path.
  `Player.pop_number` gives chunky Pixelify numbers to players and creeps.
- C: bag item casts grow 12% a level and are tinted white, gold, then purple (`Player._level_fx`, only for effects
  added to the scene root). Cards show "Grunt: 3 > 2 hits" (`Draft.grunt_hits`).
- Not done: damage numbers coloured by the item's level, because a hit doesn't know which bag item fired it.

Sources: [WoL all arcana (footage)](https://www.youtube.com/watch?v=cDyS1-SM2zc), [WoL run (footage)](https://www.youtube.com/watch?v=5lbIBHdQ8JU),
[Wizard of Legend review (Irrational Passions)](https://irrationalpassions.com/wizard-of-legend-review/),
[Arcana reference (Neoseeker)](https://www.neoseeker.com/wizard-of-legend/Gameplay_Information/Arcana),
[Thunder Line cooldown (wiki)](https://wizardoflegend.fandom.com/wiki/Thunder_Line),
[Hit stop game feel](https://sharik.fr/game-feel/blog/en/hit-stop-game-feel/),
[Finding the weight](https://paragraph.com/@repokuaaa/finding-the-weight-how-i-built-a-tactile-combat-system).
