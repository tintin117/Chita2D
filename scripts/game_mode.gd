class_name GameMode extends RefCounted
## Match modes. Classic: everyone picks a hero, a few drops now and then. Friendslop: everyone is the same modest Bonker
## (LMB bonk + RMB hook) and hunts at fixed camps before the last stand. Crown: Classic kits, but the
## score is time spent wearing the crown (see docs/design_pillars_and_crown_mode.md), so everyone hunts the king.
## Draft Rounds: everyone starts as the same Bonker; creep rounds and free-for-all fights with a shop between them, and
## match HP that fights take away (Draft, DraftRounds).
## Extraction: co-op survival: farm and build the camp by day (ExtractionDay), gather in the wilds by night (Extraction).
## The host picks the mode (Net.mode) and it travels with the match start, so every peer reads the same CONFIG row.

const CLASSIC := "classic"
const FRIENDSLOP := "friendslop"
const CROWN := "crown"
const CROWN_ARENA := 1 # Pillar Court
# Team markers are west first, then east. Open on opposite diagonals at equal range.
const CROWN_STARTS := [2, 7, 6, 3, 0, 5, 4, 1]
const CROWN_HEROES := ["knight", "rogue", "wizard", "ranger", "tidecaller", "shade"]
const ROUNDS := "rounds"
const EXTRACTION := "extraction"
const MODES := [CLASSIC, CROWN, FRIENDSLOP, ROUNDS, EXTRACTION]

## pickup_every / first_pickup: seconds between drops / until the first one. max_pickups: drops lying around at once.
## spawn_clear / apart: how far a drop stays from player spawns / other drops (smaller spawn_clear = drops spread over the whole arena).
## drop_after_deaths: no drops until this many players have died (0 = from the start); drop_per_deaths: after that, every
## this many deaths forces one more drop (0 = clock only). pickup_life: seconds a drop lies before it despawns (0 = never).
## channel: seconds of standing still on a drop to take it, per tier (0 = walk over it; empty = every drop is walk-over). centre_rares: rares and epics
## fall on the centre circle only. events: the match rolls a MatchEvent at FIGHT.
## Draft Rounds only: creep_time (seconds a creep round lasts at most), round_time (seconds before a fight's survivors
## are ranked by health), shop_time (seconds to shop), reward_time (the shop after a fight, with the big reward).
## Crown only: score_limit (points to win; a point per second worn), crown_delay (seconds after FIGHT until it appears),
## crown_grace (seconds a dropped crown lies untouchable), crown_reset (seconds unworn before it returns to the centre),
## crown_bounty (points for killing the king), crown_speed (the king's move speed multiplier; he also cannot dash).
const CONFIG := {
	CLASSIC: {"name": "Classic", "blurb": "Pick a hero, fight it out.", "hero_pick": true, "hero": "",
		"pickup_every": 15.0, "first_pickup": 3.0, "max_pickups": 2, "spawn_clear": 380.0, "apart": 300.0,
		"drop_after_deaths": 3, "drop_per_deaths": 3, "pickup_life": 15.0, "channel": [0.0, 0.5, 1.0], "centre_rares": true, "events": true,
		"kill_limit": 15, "time_limit": 300.0, "weapons": false, "crown": false},
	CROWN: {"name": "Crown", "blurb": "Hold for 1 pt/s. Take down the king for +3. First to 55 or highest after 3 min.", "hero_pick": true, "hero": "",
		"pickup_every": 15.0, "first_pickup": 3.0, "max_pickups": 2, "spawn_clear": 380.0, "apart": 300.0,
		"drop_after_deaths": 3, "drop_per_deaths": 3, "pickup_life": 15.0, "channel": [0.0, 0.5, 1.0], "centre_rares": false, "events": false,
		"kill_limit": 0, "time_limit": 180.0, "weapons": false, "crown": true,
		"score_limit": 55, "crown_delay": 5.0, "crown_grace": 1.0, "crown_reset": 6.0, "crown_bounty": 3, "crown_speed": 0.90},
	FRIENDSLOP: {"name": "Friendslop", "blurb": "Hit camps or get your first KO for skills. Hunt Boss Bonker. Last alive wins. No respawns in the final minute.", "hero_pick": false, "hero": "bonker",
		"pickup_every": 0.0, "first_pickup": 0.0, "max_pickups": 0, "spawn_clear": 250.0, "apart": 350.0,
		"drop_after_deaths": 0, "drop_per_deaths": 0, "pickup_life": 0.0, "channel": [], "centre_rares": false, "events": false,
		"kill_limit": 0, "time_limit": 225.0, "weapons": true, "crown": false},
	ROUNDS: {"name": "Draft Rounds", "blurb": "Farm creeps, shop, then fight. Lose all your HP and you are out.", "hero_pick": false, "hero": "bonker",
		"pickup_every": 15.0, "first_pickup": 0.0, "max_pickups": 0, "spawn_clear": 380.0, "apart": 300.0,
		"drop_after_deaths": 0, "drop_per_deaths": 0, "pickup_life": 0.0, "channel": [], "centre_rares": false, "events": false,
		"kill_limit": 0, "time_limit": 0.0, "weapons": false, "crown": false, "creep_time": 45.0, "round_time": 75.0, "shop_time": 20.0, "reward_time": 40.0},
	EXTRACTION: {"name": "Extraction", "blurb": "Co-op survival. Farm and build by day, raid the wilds by night.", "hero_pick": true, "hero": "",
		"pickup_every": 15.0, "first_pickup": 0.0, "max_pickups": 0, "spawn_clear": 380.0, "apart": 300.0,
		"drop_after_deaths": 0, "drop_per_deaths": 0, "pickup_life": 0.0, "channel": [], "centre_rares": false, "events": false,
		"kill_limit": 0, "time_limit": 0.0, "weapons": false, "crown": false},   # timers and loot: ExtractionRules, Extraction
}

## Seconds of channel to take a drop of `tier` in `mode` (0 = walk over it).
static func channel_time(mode: String, tier: int) -> float:
	var times: Array = cfg(mode).get("channel", [])
	return float(times[clampi(tier, 0, times.size() - 1)]) if not times.is_empty() else 0.0

static func valid(mode: String) -> bool:
	return CONFIG.has(mode)

## The config row of a mode (unknown ids fall back to Classic).
static func cfg(mode: String) -> Dictionary:
	return CONFIG.get(mode, CONFIG[CLASSIC])

static func is_friendslop(mode: String) -> bool:
	return mode == FRIENDSLOP

## True when the score is crown time, not kills.
static func is_crown(mode: String) -> bool:
	return bool(cfg(mode).get("crown", false))

## True when the match is a run of rounds with a shop between them.
static func is_rounds(mode: String) -> bool:
	return mode == ROUNDS

## True in the co-op day camp / night raid mode (see ExtractionLevel).
static func is_extraction(mode: String) -> bool:
	return mode == EXTRACTION

static func next(mode: String) -> String:
	return MODES[(MODES.find(mode) + 1) % MODES.size()]

static func title(mode: String) -> String:
	return cfg(mode).name
