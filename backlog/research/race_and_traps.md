# Race tracks, traps and replay value: research for Chita

2026-12-17. Question: how do Dota/WC3 race and escape customs and party games make a race chaotic and worth replaying, and what fits Chita (top-down iso, one hero, knockback, Off-Balance, water ring-outs, 8 players online)?

Claims marked *(unverified)* come from general knowledge. No source found for them in this pass.

## (a) Reference games

**Dota Run (Dota 2 custom).** Up to 10 Miranas race "around an obstacle-laden course, firing off powerups and generally screwing each other over". The obstacles are Dota heroes and spells turned into hazards. Everyone starts with a Force Staff (a short self-push) on a long cooldown, best kept to dodge other players' antics. A match is first to 30 points, which is about 3-4 runs of the course. Points come from finish order per run, so a bad run can be made up. [PC Gamer](https://www.pcgamer.com/dota-2-custom-game-of-the-week-dota-run), [PC Gamer best customs](https://www.pcgamer.com/best-dota-2-custom-games)

**Dota Dash (Dota 2 custom).** A kart racer on Dota maps: collect power-ups, drop bananas behind you. [PC Gamer](https://www.pcgamer.com/dota-2-gets-its-own-kart-racer-in-the-form-of-dota-dash), [Dota 2 search summary](https://www.pcgamer.com/au/dota-2-custom-game-of-the-week-dota-run/)

**Ice Escape / escape maps (WC3, remade in Dota as DOTA Escape and Escape the Undying Dead).** A team slides through stages. Difficulty comes from the terrain more than from patrolling units. Normal ice slides, mirror ice reverses turning, dark ice blocks turning, speed ice is faster. Snow kills after a short grace period. Some maps are 100% mirror ice. Dead players are revived when a living teammate touches them, so one survivor can rescue the run *(revive rule unverified)*. [Hive: Ice Escape template](https://www.hiveworkshop.com/threads/ice-escape-template-v2-5.240997), [Hive: sliding heroes](https://www.hiveworkshop.com/threads/looking-for-a-particular-custom-map-heroes-sliding-on-ice.264722/latest), [DOTA Escape](https://github.com/E-Feng/DOTA_Escape1)

**Run Kitty Run (WC3).** Kitties cross a town or maze while patrolling dogs and wolves try to catch them. Players run over circles to "save" people for gold and XP, then buy items and skills. A WTF variant gives every kitty one of 33 spells and doubles everyone's speed. The round restarts when every kitty is dead. [wc3maps](https://wc3maps.com/map/111818), [Hive: RKR WTF](https://www.hiveworkshop.com/resources/run-kitty-run-wtf-v0-43.3479/), [WC3 Tracker](https://wc3tracker.com/map/run-kitty-run)

**Pudge Wars (WC3 then Dota 2).** Two teams of 5 Pudges stand on either side of an uncrossable river. The only weapon is a hook, and 1 hook = 1 kill. First to 50/100/150 wins (voted in the lobby). Hook range and latch radius can be upgraded. Runes drift down the river and must be hooked to claim them. It shows that a hook plus a hazard line can carry a whole mode. [Dota 2 Wiki](https://dota2.fandom.com/wiki/Custom_Games), [Steam changelog](https://steamcommunity.com/sharedfiles/filedetails/changelog/470524658), [Hive](https://www.hiveworkshop.com/threads/pudge-hook-wars-v2-7d-ai.260855)

**Sheep Tag (WC3).** Sheep build a base of farms and blockers. Wolves hunt them and earn gold by breaking buildings. Caught sheep are freed when a teammate touches the pen. Some variants make a wolf who kills a sheep swap roles with it. [Hive tag-map tutorial](https://www.hiveworkshop.com/threads/tag-map-creation.91854), [Archangel's Sheep Tag](https://www.hiveworkshop.com/threads/archangels-sheep-tag-roc.158968/latest)

**Fall Guys.** An "episode" of 4-5 rounds drawn from Race, Survival, Team and Final types, with the field shrinking each round. Obstacles: Door Dash has fake doors, so you guess which ones break. Block Party has walls with holes sweeping the platform toward the slime. Slime Climb has sweepers, fans, hammers and conveyors while the slime rises. Hex-A-Gone has floor tiles that drop once stood on. Dizzy Heights has spinning plates and rolling balls, and its remixes add pendulums and a Big Yeetus (giant spinning launcher). Many rounds have layout variants, so the same round is not identical twice. [Push Square](https://www.pushsquare.com/guides/fall-guys-all-rounds-and-how-to-win-every-game-type), [Gamepressure](https://www.gamepressure.com/fall-guys-ultimate-knockout/main-types-of-games/z2d7af), [Dizzy Heights wiki](https://fallguysultimateknockout.fandom.com/wiki/Dizzy_Heights)

**Ultimate Chicken Horse.** Each round, players pick a block or trap from a Party Box and place it on the level, then everyone runs it. The level keeps every placement and gets more lethal each round. If everyone finishes ("too easy") or nobody does ("too hard"), nobody scores, so traps must be cruel but beatable. You get no points for trapping others unless you finish yourself. [UCH rules wiki](https://ultimate-chicken-horse.fandom.com/wiki/File:Rules_-_Modifiers.png), [The Skinny](https://www.theskinny.co.uk/tech/gaming/ultimate-chicken-horse), [Clever Endeavour](https://cleverendeavourgames.freshdesk.com/support/solutions/articles/32000028991-custom-rules-and-presets)

**Mario Kart.** The item you get depends on your position (MK7) or your distance behind the leader (MK8). Players at the back get the Blue Shell, Bullet Bill and Star, and the leader gets weak items. This is the standard catch-up rule. [MarioWiki MK8 odds](https://www.mariowiki.com/Mario_Kart_8_item_probability_distributions), [Wikipedia: Blue shell](https://en.wikipedia.org/wiki/Blue_shell)

**SpeedRunners.** The camera follows the leader. Anyone who falls off-screen is out, and after the first elimination the screen keeps shrinking. The Golden Hook grabs the player in front, pulls them back and flings you ahead. Spikes, lasers and pits line the fast sections. [Wikipedia](https://www.wikipedia.org/wiki/SpeedRunners), [GamesRadar](https://www.gamesradar.com/haste-hatred-and-grappling-hooks-you-should-be-playing-speedrunners)

**Super Bomberman R (Revenge Cart).** An eliminated player rides a cart along the arena edge and throws bombs in. Landing a kill puts them back in the arena. It can be switched off. Bomberman World's "Misobon" did the same. [GodIsAGeek](https://godisageek.com/reviews/super-bomberman-r-review/), [Bomberman World](https://randomhoohaas.flyingomelette.com/bomb/psx-wo/battle.html), [TV Tropes](https://tvtropes.org/pmwiki/pmwiki.php/VideoGame/BomberMan)

**Gang Beasts.** Each stage has one hazard that ends fights. Grinder: rotating drums you throw people into. Trucks: you fight on moving trucks and must duck road signs. Subway: a train arrives on a timer, announced by a horn and lights. [ludo.guide](https://www.ludo.guide/guide/gang-beasts/mastering-specific-stage-hazards), [sirusgaming](https://sirusgaming.com/gang-beasts-preview)

**Stick Fight / Boomerang Fu.** Short last-one-standing rounds on a randomly chosen level, with weapons falling from the sky. Stick Fight levels add spikes, lasers and black holes. In Boomerang Fu you collect stacking power-ups mid-round and hold at most 3. Rounds last seconds, so a death costs little. [Steam: Stick Fight](https://store.steampowered.com/app/674940/Stick_Fight_The_Game/), [TV Tropes](https://tvtropes.org/pmwiki/pmwiki.php/VideoGame/StickFight), [Wikipedia: Boomerang Fu](https://en.wikipedia.org/wiki/Boomerang_Fu)

**Peak.** A co-op climb through biomes with stamina and ropes. The island changes every 24 hours, so there is always a new route to scout. Critics called it "the best friendslop". It sold 1M copies in about 6 days. [PC Gamer](https://www.pcgamer.com/games/adventure/peak-review), [GosuGamers](https://www.gosugamers.net/entertainment/news/75783-co-op-climbing-indie-hit-peak-sells-one-million-copies-in-just-six-days-on-steam)

### Patterns
1. **Players' attacks count for more than the track.** Dota Run, SpeedRunners and Mario Kart all give players tools to screw each other. A track with no interference is a time trial, which is why the open-arena Slop Race fell flat.
2. **Hazard lines turn small hits into kills.** Pudge Wars' river, Gang Beasts' grinder and Fall Guys' slime work like Chita's water: a weak hit near the edge is a kill.
3. **Points over several runs, plus a catch-up rule**, keep 8 players engaged after one bad run.
4. **Eliminated players keep playing** (Revenge Cart, Sheep Tag rescues, escape revives).
5. **Freshness comes from variation**: layout variants, randomised levels, daily maps, levels players build.

## (b) Top 15 mechanics for Chita, ranked

| # | Mechanic | Why it creates moments in Chita | Cost | From |
|---|---|---|---|---|
| 1 | **Narrow track over water** (bridges, causeways, 1-2 tiles wide where it matters) | Any bonk or hook becomes a possible ring-out. Racers stay close together, so fights happen without being forced. | Low (tiles) | Pudge Wars, Fall Guys slime |
| 2 | **Rotating sweeper / log** across the bridge, knockback with no damage | Timing puzzle plus a griefing tool: bonk someone into its path. Reuses existing knockback. | Low | Fall Guys Block Party, Slime Climb |
| 3 | **Revenge spirits**: ringed-out or finished players float around and can trigger traps or drop items. A ringed-out spirit can buy back in early by causing someone else's ring-out | Nobody waits around, and finished leaders become trap masters. 8-player friendly. | Med | Bomberman Revenge Cart, Sheep Tag |
| 4 | **Points over several heats**: finish order gives 10/8/6..., first to N points, 3-4 heats | One fall doesn't end your match. Matches Dota Run's first-to-30. | Low | Dota Run, Fall Guys |
| 5 | **Leader-weighted drops**: sky drops land near the back, and back runners get the strong items (big hook, shockwave) | Built-in comebacks, and the drop system already exists. | Low | Mario Kart |
| 6 | **Swap hook / "Golden Hook"** item: a hook that swaps places with the player ahead | One hit decides the race. Reuses the RMB hook. | Low-Med | SpeedRunners |
| 7 | **Slide/ice tiles** (normal, mirror, no-turn) | Movement becomes a skill check, and knockback carries much further, so bonks hit harder. | Med (movement state) | WC3 Ice Escape |
| 8 | **Collapsing tiles**: cracked islands that sink a moment after being stepped on | Racers ahead leave holes for the ones behind, and routes change during a heat. | Med | Fall Guys Hex-A-Gone |
| 9 | **Timed hazard with a loud warning** (geyser chain, a wave washing over the causeway, a ferry that leaves on a timer) | Readable chaos: everyone hears the horn and the pack bunches up or scatters. Geyser already exists. | Low | Gang Beasts Subway |
| 10 | **Risky shortcuts**: a stepping-stone path over water, a geyser launch over a gap, or quicksand that is faster but slows you | Choice and skill expression, and something to discover on later runs. | Low | Fall Guys, Peak |
| 11 | **Fake doors / gamble gates**: some gates break, some bounce you back | Laughs and pile-ups, and players learn the gates over runs (seeded random). | Low | Fall Guys Door Dash |
| 12 | **Rolling boulders / bumpers** sent down a lane | Area denial that scales with player count. | Med | Dizzy Heights, Dota Run |
| 13 | **Patrolling hazards** (crabs, wolves, fire spirits that knock back on contact) | Escape-map flavour, and NPCs to bonk into players. | Med | Run Kitty Run, escape maps |
| 14 | **Player-placed traps between heats**: each player places one trap from a random box, and they pile up over heats | Each heat is different, and the track becomes the players' own creation. | High | Ultimate Chicken Horse |
| 15 | **Shrinking leash camera**: whoever falls too far behind the leader is out. Use only in a "sprint" variant | Constant pressure on stragglers, and the heat can't drag on. | Med (camera already follows) | SpeedRunners |

Skipped: kart physics (Dota Dash) because it changes the hero, and daily maps (Peak) because content cost is too high for now.

## (c) Mode pitches

### 1. Gauntlet Run: obstacle race track (Dota Run / Ice Escape)
A long fixed track (about 6000-8000 px) wound across the big level, built from 4-5 themed sections: a reed marsh (hide and ambush), a sweeper bridge, ice flats with mirror ice, a geyser launch over a lagoon, and a collapsing-island final stretch. The camera follows each player, with a minimap ribbon showing race order. **Loop:** heats of about 90 s. Ring-out sends you back to the last section checkpoint after 3 s, and while waiting you are a spirit who can trigger the nearest trap once. Drops fall near the back of the pack. Each heat scores 10/8/6/5/4/3/2/1. Racers who finish become spirits for the rest of the heat. **Win:** first to 30 points over 3-4 heats. Each heat flips one section's variant (seeded) so the route stays fresh.

### 2. Bridge Brawl Relay: team race (Pudge Wars plus relay)
Two teams of 4 race the same narrow loop in opposite directions, so the lanes meet head-on at two crossing bridges over deep water. **Loop:** each team carries a lantern. Only the carrier scores laps, and anyone hit while carrying drops it. Teammates escort, hook enemies off bridges, or hook the dropped lantern back. Ringed-out players respawn at their team's dock after 4 s. A geyser timer at the crossings resets the order of play every 20 s. **Win:** first team to 5 lantern laps, or the most laps after 4 minutes. Makes the existing hook a team tool.

### 3. Trap Workshop: building race (Ultimate Chicken Horse)
A short arena course (about 2500 px) from start dock to goal flag over water. **Loop:** before each heat, every player draws 1 of 3 trap cards (sweeper, slide tile, geyser, quicksand patch, boulder chute, plank bridge) and places it in a 15 s build phase. Placed traps stay for every later heat. Then everyone races, bonks and hooks allowed. Finishers score by order. A player who placed a trap that ringed out a rival scores +1, but only if they finished themselves. If all 8 finish, nobody scores ("too easy"). **Win:** first to 20 points, usually 5-7 heats. The cost is the placement UI. Ship #1 first and reuse its traps.

## Sources (extra)
- [GameSkinny: 5 Dota 2 arcade games](https://www.gameskinny.com/listicle/5-great-dota-2-arcade-games-no-quarters-necessary/)
- [MarioWiki MK7 odds](https://mariowiki.com/Mario_Kart_7_item_probability_distributions)
- [Rankedboost: WC3 custom maps (Area of Ice Escape, Run Kitty Run)](https://rankedboost.com/warcraft-3/custom-maps/)
- [Haunted Colosseum (pendulum, spike traps)](https://www.dota2.com/hauntedcolosseum/?l=english)
