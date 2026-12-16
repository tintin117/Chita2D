class_name GameMode extends RefCounted
## Match modes. Classic: everyone picks a hero, a few drops now and then. Friendslop: everyone is the same modest Bonker
## (LMB bonk + RMB hook) and the power comes from the drops, which fall often and in numbers. Crown: Classic kits, but the
## score is time spent wearing the crown (see docs/design_pillars_and_crown_mode.md), so everyone hunts the king.
## Draft Rounds: everyone starts as the same Bonker; creep rounds and free-for-all fights with a shop between them, and
## match HP that fights take away (Draft, DraftRounds).
## Extraction: co-op survival: farm and build the camp by day (ExtractionDay), gather in the wilds by night (Extraction).
## The host picks the mode (Net.mode) and it travels with the match start, so every peer reads the same CONFIG row.

const CLASSIC := "classic"
const FRIENDSLOP := "friendslop"
const CROWN := "crown"
const ROUNDS := "rounds"
const EXTRACTION := "extraction"
const RACE := "fs_race"   ## Friendslop mini-games (Minigame): the same Bonker and drops, but a shared goal instead of kills
const GOLD := "fs_gold"
const HILL := "fs_hill"
const MODES := [CLASSIC, CROWN, FRIENDSLOP, RACE, GOLD, HILL, ROUNDS, EXTRACTION]

## pickup_every / first_pickup: seconds between drops / until the first one. max_pickups: drops lying around at once.
## spawn_clear / apart: how far a drop stays from player spawns / other drops (smaller spawn_clear = drops spread over the whole arena).
## drop_after_deaths: no drops until this many players have died (0 = from the start); drop_per_deaths: after that, every
## this many deaths forces one more drop (0 = clock only). pickup_life: seconds a drop lies before it despawns (0 = never).
## channel: seconds of standing still on a drop to take it, per tier (0 = walk over it; empty = every drop is walk-over). centre_rares: rares and epics
## fall on the centre circle only. events: the match rolls a MatchEvent at FIGHT.
## Draft Rounds only: creep_time (seconds a creep round lasts at most), round_time (seconds before a fight's survivors
## are ranked by health), shop_time (seconds to shop), reward_time (the shop after a fight, with the big reward).
## Mini-games only: minigame (the Minigame game id), score_limit (gates / gold / seconds to win), time_limit (seconds;
## the lobby's time and kill limits do not apply).
## Crown only: score_limit (points to win; a point per second worn), crown_delay (seconds after FIGHT until it appears),
## crown_grace (seconds a dropped crown lies untouchable), crown_reset (seconds unworn before it returns to the centre),
## crown_bounty (points for killing the king), crown_speed (the king's move speed multiplier; he also cannot dash).
const CONFIG := {
	CLASSIC: {"name": "Classic", "blurb": "Pick a hero, fight it out.", "hero_pick": true, "hero": "",
		"pickup_every": 15.0, "first_pickup": 3.0, "max_pickups": 2, "spawn_clear": 380.0, "apart": 300.0,
		"drop_after_deaths": 3, "drop_per_deaths": 3, "pickup_life": 15.0, "channel": [0.0, 0.5, 1.0], "centre_rares": true, "events": true,
		"kill_limit": 15, "time_limit": 300.0, "weapons": false, "crown": false},
	CROWN: {"name": "Crown", "blurb": "Grab the crown, wear it to score. Everyone hunts the king.", "hero_pick": true, "hero": "",
		"pickup_every": 15.0, "first_pickup": 3.0, "max_pickups": 2, "spawn_clear": 380.0, "apart": 300.0,
		"drop_after_deaths": 3, "drop_per_deaths": 3, "pickup_life": 15.0, "channel": [0.0, 0.5, 1.0], "centre_rares": false, "events": true,
		"kill_limit": 0, "time_limit": 300.0, "weapons": false, "crown": true,
		"score_limit": 60, "crown_delay": 5.0, "crown_grace": 2.0, "crown_reset": 10.0, "crown_bounty": 2, "crown_speed": 0.85},
	FRIENDSLOP: {"name": "Friendslop", "blurb": "Same hero for all. Loot the drops, wreck your friends.", "hero_pick": false, "hero": "bonker",
		"pickup_every": 4.5, "first_pickup": 1.5, "max_pickups": 5, "spawn_clear": 250.0, "apart": 350.0,
		"drop_after_deaths": 0, "drop_per_deaths": 0, "pickup_life": 0.0, "channel": [], "centre_rares": false, "events": false,
		"kill_limit": 20, "time_limit": 300.0, "weapons": true, "crown": false},
	RACE: {"name": "Slop Race", "blurb": "Three heats through the gates. Points for every place; the last heat counts double. Bonk the leader.", "hero_pick": false, "hero": "bonker",
		"pickup_every": 6.0, "first_pickup": 2.0, "max_pickups": 4, "spawn_clear": 250.0, "apart": 350.0,
		"drop_after_deaths": 0, "drop_per_deaths": 0, "pickup_life": 0.0, "channel": [], "centre_rares": false, "events": false,
		"kill_limit": 0, "time_limit": 480.0, "weapons": true, "crown": false, "minigame": "race", "score_limit": 8},
	GOLD: {"name": "Gold Rush", "blurb": "Grab the coins. Die and you drop half your gold. First to 25.", "hero_pick": false, "hero": "bonker",
		"pickup_every": 6.0, "first_pickup": 2.0, "max_pickups": 4, "spawn_clear": 250.0, "apart": 350.0,
		"drop_after_deaths": 0, "drop_per_deaths": 0, "pickup_life": 0.0, "channel": [], "centre_rares": false, "events": false,
		"kill_limit": 0, "time_limit": 150.0, "weapons": true, "crown": false, "minigame": "gold", "score_limit": 25},
	HILL: {"name": "King of the Hill", "blurb": "Stand in the moving ring alone to score. Shove everyone else out.", "hero_pick": false, "hero": "bonker",
		"pickup_every": 6.0, "first_pickup": 2.0, "max_pickups": 4, "spawn_clear": 250.0, "apart": 350.0,
		"drop_after_deaths": 0, "drop_per_deaths": 0, "pickup_life": 0.0, "channel": [], "centre_rares": false, "events": false,
		"kill_limit": 0, "time_limit": 150.0, "weapons": true, "crown": false, "minigame": "hill", "score_limit": 30},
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

## Friendslop and its mini-games: the Bonker, the weapon drops.
static func is_friendslop(mode: String) -> bool:
	return mode == FRIENDSLOP or minigame(mode) != ""

## The mode's Minigame id ("race", "gold", "hill"), or "" for an ordinary match.
static func minigame(mode: String) -> String:
	return str(cfg(mode).get("minigame", ""))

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
