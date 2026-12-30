# Sound notes

## 2026-12-30: hero action and skill pass 1 (code only, no new recordings)
- Sfx.play: a name with several takes never plays the same take twice in a row; pitch jitter +-4 %, level jitter +-1.5 dB.
- Spell.sfx_body + Sfx.play_layered: a quiet second recording starts with the cast sound. Used on the melee combo finisher (slam under the swing).
- Spell.sfx_delay: melee basics hold the whoosh back by windup * 0.5 so it meets the blade. UNVERIFIED by ear; judge it, or set it to 0.
- Not measured: loudness / clipping of the .ogg files (no ffmpeg here to decode them).

## Missing recordings (nothing generated to fill them)
- Metal / blade-on-body hit and arrow-hit-flesh (every hit is one punch sound today).
- Magic impact (bolt / orb burst), distinct from the cast.
- Single-take sounds that repeat: bow, zap, ult, bomb_boom, kill, win, crown, respawn.
- Hero footsteps and dash landing.
Source rule: CC0 only, listed in assets/audio/LICENSE.txt.

## 2026-12-30: pass 2, new real recordings (Kenney "50 RPG sound effects", CC0, see assets/audio/LICENSE.txt)
- footstep (10 takes): one quiet step per 78 px walked, every peer, positional (Player._tick_steps). Level -16 dB: JUDGE BY EAR.
- clang (3 takes, a struck metal pot used as foley): Rebound Shield bounces, replacing the pitched "hit".
- chop (1 take): body thud layered under heavy hits (hit_big).
- Still missing: blade/arrow flesh hit, magic impact, extra takes for bow/zap/ult/bomb_boom. Kenney's own site blocks downloads; ask for a Freesound or other OpenGameArt pack.
- The clips are stereo and not level-matched like older ones; not measured (no ffmpeg).
