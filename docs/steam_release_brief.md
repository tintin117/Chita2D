# Chita | Steam 1.0 proposal

**Hook your friend off a rocket launcher. Steal it. Become everyone's next target.**

Design review of the current working tree. All tuning below is a playtest proposal. Assume Windows, online groups and solo bots. Four fighters are the tuning baseline. Verify two and eight separately before advertising a player range.

## Two reasons to play

| Mode | What players learn | What to ship |
|---|---|---|
| Friendslop, default | Where to stand, when to hook, when to steal | Equal Bonkers, temporary weapons, marked leader worth two points, first to 10 points or highest after 180 seconds |
| Crown | Who to chase, when to disengage, which hero suits me | Hero select with six tested picks, existing 60-point target, +2 for killing the holder, 180-second cap, match events off for the first test |

Use a bounty poster over the Friendslop leader and reserve the physical crown for Crown. Explain the difference on the score bar. Show a 10-second tiebreak countdown on a tied finish, then declare a draw if still tied. Check Crown's bounty crossing 60 immediately, even when the killer hasn't picked up the crown.

Start with FFA and three distinct maps. Test Pillar Court for cover, Three Bridges for hook fights and Four Quarters for flanks. Keep Classic, Draft Rounds, Auto Arena, Extraction and team variants in development. Classic duplicates the kill race. The other three need their own teaching, pacing and balance work. Keep Gym under Learn. Use one release list for solo, host, network validation and defaults.

## Friendslop | First tuning card

The current host attempts a drop at 1.5s and every 4.5s after. Five ignored items can stop the clock from producing loot indefinitely. At neutral weights the 36 entries total 47.5. Direct weapons weigh 24.2 (51%), passives 6 (13%) and one-use ults 2.5 (5%). Mystery adds another route to weapons. The chance of no direct ult in 13 independent neutral rolls is (1 − 2.5/47.5)^13, about 50%. These are arena offers, never guaranteed personal pickups. Catch-up and a full floor change the actual distribution.

The bigger issue is that a player dodging across an item can change their attack, replace a passive or spend the opportunity to hold a different ult. Meanwhile a single table can produce the biggest spectacle on the first roll. Give the group a predictable rhythm and let opponents create the surprise.

**Test A, isolate pacing.** Compare the current build with the same 15-point target and 300-second clock. Start at 3s, repeat every 6s, cap at three and expire at 15s with the existing last-three-second blink. Keep weights unchanged. At most 30 scheduled offers in 180 seconds versus 40 today, down 25%. With no claims the new schedule still turns over. Measure actual offers, claims and accidental swaps.

**Test B, give the round an arc.** Keep A's schedule. Try 10 points and 180 seconds. Use shuffled bags without replacement, one entry per scheduled drop. The host picks the item and broadcasts it. Never roll mystery from the unrestricted pool.

| Elapsed | Bag for four fighters | Player decision |
|---|---|---|
| 0–29s | 2 Slingshots, 2 War Hammers, 1 Speed | Learn hook range and steal a predictable weapon |
| 30–119s | 7 weapons from Slingshot, Hammer, Boomerang and Bomb Launcher, 3 passives from Tide, Bulwark and Vampire, 3 heals, 2 Speed | Pick a fighting style and find someone to counter |
| 120–179s | 4 regular weapons, 2 heals, 1 Speed and 3 headline items | Fight for a visible prize or ambush the winner |

Reserve the first, fourth and seventh finale slots for Rocket Launcher, Meteor ult and Giant in shuffled order. Show the location and item two seconds early. Use reachable contested ground with two exits. If the leader reaches 8 first, enter the finale immediately on the next drop and cycle the bag if needed. Avoid consecutive identical weapons. If a player already holds a weapon or passive, require a deliberate swap input. Empty slots stay walk-over. Teach this on the first occupied slot.

Keep the leader bounty. Remove the extra rarity bias and retain spatial help only on regular drops. Start with 30% chance to place near the last-place player at four points behind, scaling linearly from zero. Never move the announced prize. Try healing 30% instead of 50% (33 vs 55 HP on a 110 HP Bonker). Bench Double Damage, random transformations, mystery boxes and extra ults until players can explain deaths. Keep one ridiculous moment in rotation from day one. Test the bomb as a possible replacement for Giant if the finale feels generic.

**Sensitivity.** At ten offers a minute, equal shares before missed pickups are 5 per player in duos, 2.5 at four and 1.25 at eight. If duos hoard or eight players starve, test one per 9s at two and paired regular drops at opposite sides every 6s at eight. Keep headline items single and adjust floor caps and bag counts accordingly. If most rounds end before the finale, move its trigger earlier before raising the score target.

## What makes this a complete evening

| Audience | First game | Next five games | Return visits | Cost |
|---|---|---|---|---|
| Primary, friend groups | Friends-only lobby, invite, play immediately | Optional best of three, rotating maps, running score and existing awards | Rivalry stats and cosmetic titles | Series must allow a graceful exit |
| Secondary, solo and pairs | One-click bot match with optional prompts | Short challenges using real match rules, optional bot fill | Personal bests, hero mastery and weapon stickers | Needs bot testing on every shipped arena |
| Protected, experienced players | Clear rules and consistent controls | Crown rewards positioning and kit knowledge | Visible feats with equal combat power | Ranked ladders and long build runs are outside 1.0 |

Start with one local trophy shelf. Examples include stealing a marked prize after a hook, beating the bounty leader three times, and winning Crown with three heroes. Show progress on results. All heroes and combat items available immediately. Skip currencies, daily chores and permanent stat boosts.

## Release checks in priority order

1. **First session.** Default to Friendslop. Offer Play with Friends, Play Solo and Learn. Start solo directly against three bots. Teach Bonk, Hook and the next drop with contextual prompts. Display weapon uses, expiry and the source of the last lethal hit. Keep the score target visible.
2. **Party continuity.** Add friends-only hosting alongside the public browser. Test invites with the game closed and open, full and stale rooms, host exit, failed joins and mismatched versions. Add online rematch and next-map actions to results, keeping the party together. Show guests who controls the next round.
3. **Release build.** Replace the development App ID 480 in the Steam initialization path with the game's assigned ID. Keep the test ID file out of the shipping package. Hide Playtest and bot debug controls. Check clean Windows install, first launch, settings persistence, offline bot play, controller navigation if advertised, readable text at small resolutions, credits and asset licenses.
4. **Store promise.** Capture an actual hook theft, the instant retaliation and friends chasing the bounty in the opening trailer sequence. Show Crown and solo bots separately. State online, solo, supported inputs and tested player counts precisely. Avoid implying couch play. Prepare capsule art, gameplay screenshots, a short description, support contact and a tested rollback build.

## Decide with strangers to the build

Run four groups of four friends through baseline, A and B in varied order on the same map. Observe silently first. Record seconds to first claim, claims per player, wasted swaps, time at floor cap, score gap, death source, match length and voluntary rematches. Ask each player privately what killed them, what they would do differently and which mode they want next. Repeat with two and eight players plus a solo fresh install.

Provisional goals for four players are 12 of 16 explaining the last death correctly, 12 of 16 claiming something in the first 45 seconds, median round length 120–180 seconds and three of four groups starting another game unprompted. Treat these as directional checks. If deaths are clear but groups stop, investigate pacing and replay value. If deaths are unclear, fix cues before reducing damage.

## Implementation references

- Modes and actual limits — scripts/game_mode.gd, scripts/net/net.gd, scenes/pvp_match.gd. The mode row says 20 kills. The match reads lobby defaults of 15 and 300s. Reconcile these before tuning.
- Drop schedule, leader and catch-up — scenes/pvp_match.gd. Weights, substitutions and lifetimes — scripts/pvp_pickup.gd, scripts/fs_loot.gd, scripts/fs_weapon.gd, scenes/player/player.gd. Scope changes to Friendslop because Draft shares definitions.
- Update tests/test_friendslop.gd when changing mode cycling or expiry. Add deterministic checks for bag counts, early finale, cap recovery and bounty scoring. Verify host and clients see the same pickups and winner.
- Menu, results and release — scenes/main_menu.gd, scenes/ui/match_overlay.gd, scenes/pvp_match.gd, export_presets.cfg and steam_appid.txt.
