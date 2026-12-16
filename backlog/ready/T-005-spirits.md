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
