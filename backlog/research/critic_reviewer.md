# Chita: good hands, nothing to do with them

*Critic's review, 2026-12-17. Read from the code and screenshots, not a hands-on session.*

The Bonk lands and a ring-out SPLASH gets a laugh. But this is a combat demo dressed up as a party game, and two matches in my group would echo your testers. **Score today: 5/10.**

## 1. Wicked points (ranked)

1. **No session.** `_end` → results → "Back to lobby" (`scenes/pvp_match.gd _continue_from_results`). Each mini-game is a separate lobby pick among 8 modes (`GameMode.MODES`). There are no rounds, no running standings and no "next game". Fall Guys and Ultimate Chicken Horse are built on that spine. Without it, every match is a dead end.
2. **No match shape.** Respawn takes 3 s (`player.gd RESPAWN_TIME`), at the spawn farthest from everyone (`_pick_spawn`). Events are off in every Friendslop mode (`"events": false`). There is no escalation, no sudden death and no final-30-seconds rule. Minute 4 plays like minute 1.
3. **The arena never does anything.** The only interactions are water plus five terrain kinds (`terrain.gd`). Four of them are passive stat zones, and only the geyser makes a moment. Nothing moves, breaks or can be triggered on someone else. Drops even fall in the same places in the same order every match, because the seed is fixed (`docs/morning_review.md`). "Nothing to explore" is literally true.
4. **Drops are confetti.** In Friendslop one falls every 4.5 s, up to 5 lie around, they never despawn and you just walk over them. The table has 40 kinds (`pvp_pickup.gd FS_WEIGHTS`), including ten passives drawn as "P" and ten ults drawn as "U". Nobody fights over a drop when another lands 4 s later. Weapons also replace the Bonk (`fs_weapon.gd`, slot 0), so your character changes every 15 s.
5. **Slop Race is a walk behind an arrow.** `build_course` picks 8 random points 450–1000 px apart, with no track, no hazards, no shortcut and no route choice. Gate 1 sits within 260 px of the centre, so the start is a pile-up (the screenshot shows a SPLASH and a player DOWN at gate 1). Dying is a lottery: the farthest-spawn respawn can put you ahead of your gate or far behind it.
6. **King of the Hill rarely pays anyone.** You only score when you are alone in the ring (`_inside_hill().size() == 1`). With 6–8 Bonkers in a 170 px ring it is contested almost all the time. Winning takes 30 s on a 150 s clock, so most games end on the timer.
7. **Gold Rush has no greed choice.** A coin goes straight to your score (`_claim_coin`) and clumps fall at random. Coins that spill into the water are lost, which is the best rule here, but it is wasted when nobody is ever carrying anything.
8. **Kill races reward the vulture.** Friendslop is first to 20 kills. Your own pillars doc (§3) names this problem and keeps the mode as the default.

## 2. The first five minutes (6 friends)

- **0:00–0:45** Eight modes in the lobby. They pick Friendslop.
- **0:45–1:45** The peak: bonks, hooks, the first SPLASH.
- **1:45–2:45** Drops everywhere: a gatling, a rocket, a "P" nobody can read. It's louder, but the fights are the same.
- **2:45–3:30** The board reads 12 vs 3. The two at the bottom see that the only catch-up is a slightly better drop (`catchup`). **They check out here.**
- **3:30–5:00** Results, then back to the lobby. "What else is there?" They try Race, follow an arrow for two minutes, and go back to Friendslop once before quitting.

## 3. Five changes that would raise my score

1. **Slop Cup, a 6-round night.** One button. The game deals out Race, Gold, Hill, Crown and Brawl, 90–120 s each, scored 5/3/2/1 by placement. A 10 s standings reveal sits between rounds. Last place picks the next round's modifier from two options. In the final, points behind become seconds of head start. *Clip: last place picks Double Knockback and rings out the leader in the final.*
2. **One lever per arena.** Each map gets a set piece any player can trigger: a pressure plate everyone can see, 30 s cooldown, 1 s telegraph. Four Quarters' bridges retract, The Wheel's spokes flood, the Colosseum's braziers vent. Also stop seeding the drops. *Clip: "I pulled it while three of them were on the bridge."*
3. **Race on a real course.** Author a looped track per arena through geysers, quicksand, a narrow bridge and one risky dash-gap shortcut over water. Three laps. You respawn at your last gate. The leader glows and drops a banana every 5 s. *Clip: a hook drags the leader off the last bridge, one gate from the win.*
4. **Make carrying the risk.** In Gold Rush, coins only count once you bank them at a vault that moves every 30 s, and each carried coin makes you 2% bigger and slower. In Hill, everyone inside the ring scores, split by how many share it, and a contested ring shrinks. *Clip: a player carrying 19 coins gets hooked into the sea a tile from the vault, and the coins spray into the water.*
5. **Fewer, louder drops.** At most 2 on the ground. Each is a named crate that takes a 1 s channel to open (Classic already has channels). About 10 kinds, each with a real icon. *Clip: three Bonkers hook each other off a crate nobody manages to open.*

## 4. What NOT to do

- **No more modes, heroes, passives or drops.** The problem is structure, not content (pillar 8).
- **"Nothing to explore" doesn't mean bigger maps or meta unlocks.** It means the space has no secrets and no moving parts.
- **Don't deepen the combat.** That widens the skill gap that lost half your testers.
- **No hidden rubber-banding.** Catch-up must be visible and funny, never a silent stat bump.
- **Don't lengthen matches.** Make the night longer and each round shorter.
- **Don't judge fun from bot heat maps.** Test every change with 4 humans.
