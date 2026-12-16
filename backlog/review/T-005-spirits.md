# T-005 Finished racers become trap spirits

Why: in an 8-player race, finished and ringed-out players would wait with nothing to do. In escape maps and
Bomberman's Revenge Cart, out-of-round players keep interfering, so nobody waits (research #3).
Depends on: T-003

## Now
A finished racer would stand at the finish line.

## Change
Once you finish a heat, you become a spirit until the heat ends. A spirit floats over the track: it cannot be hit and
touches nothing. LMB drops a slime bomb at the cursor. The bomb shows a ring for 1 s, then blows racers away from it,
without damage. It recharges after 3 s. The kill feed credits ring-outs caused by spirits.

## Do not change
Racers' kits, the trap rules.

## Done when
- [ ] Test: a finished racer becomes a spirit, cannot take damage and cannot claim checkpoints or pickups
- [ ] Test: a spirit's bomb goes off after its delay and pushes racers out from its centre, with a cooldown
- [ ] Bots that finish also drop bombs, so it shows up in a bot race
- [ ] Screenshot of a spirit and a bomb

## Agent may decide
The look, delay, radius, cooldown, the bomb's name.

## Stop and ask me if
Spirit input needs a new input action that clashes with existing bindings.

## Night log (2026-12-17)
- Review 1: FAIL. In an online match, other players saw a spirit frozen at the finish: `Player._puppet_tick` stops
  for down players. Fixed in `Minigame._tick_spirits`, which eases non-owned spirits toward `net_pos`. Also added
  then: spirits stay on the map, ignore keys while chat is open, and the host's bomb cooldown has 0.5 s of slack for
  the network. Before that review, a bot race showed only one bomb per heat: the host checked the cooldown in wall
  time, and headless runs faster than real time. Now it uses game time.
- Review 2: PASS, checked with two networked instances (host + client). The client's spirit moved on the host's
  screen, its bomb reached the host and knocked the host's racer, and both peers ended the spirit at the next heat.
  A bot race dropped 19 bombs over 3 heats.
- Choices made: the spirit is the racer itself, set "down" without dying. LMB is the existing `basic` action, so
  there is no new input. Slime bomb: 1 s ring, 150 px reach, knock 1000 (a ring-out only if Off-Balance, by the
  ring-out rule), 3 s cooldown, no damage, credited to the spirit.
- Known: the spirit's HUD says DOWN. Couch player 2 drops at the mouse. A spirit can bomb the same racer over and over
  (see backlog/ideas/I-004). Clicking a HUD panel as a spirit still drops a bomb.
- Screenshots: backlog/reports/img/t005_spirit.jpg, t005_blast.jpg
