class_name PlaySettings extends RefCounted
## Local feel toggles for playtesting (Esc menu). Per player, per machine: never synced, never part of a match's rules.
## Saved to user://play_settings.cfg so a choice survives a restart.

const PATH := "user://play_settings.cfg"

## false: attacks go toward the mouse (default). true: attacks go the way you face (your last move direction), the
## cursor is ignored and ground-targeted skills land AIM_REACH ahead of you, like on a gamepad without a right stick.
static var aim_facing := false
## true: a melee basic locked onto a foe steps in (up to HeroBasic.LOCK_STEP) to reach it. false (default): it swings
## where you stand; holding the attack still walks you up to the foe (hold-to-chase).
static var melee_step := false
## true: every bot shows its state (Roam / Engage / Retreat / Objective / Hold / Potato) over its head.
static var bot_debug := false
## Use Chita's pointer for the standard arrow shape.
static var custom_cursor := true
## Apply the CRT filter to the whole game window.
static var crt_enabled := true
## Which screen the game opens on; -1: never picked, leave it where the OS puts it.
static var monitor := -1
## The secret hero (Pactknight) is on the pick screen: unlocked once with the Konami code there, kept from then on.
static var pact_unlocked := false
## The second secret hero (Six Seven): type "67" on the hero pick.
static var seven_unlocked := false

static var _loaded := false

static func load_once() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	aim_facing = bool(cfg.get_value("play", "aim_facing", aim_facing))
	melee_step = bool(cfg.get_value("play", "melee_step", melee_step))
	bot_debug = bool(cfg.get_value("play", "bot_debug", bot_debug))
	custom_cursor = bool(cfg.get_value("display", "custom_cursor", custom_cursor))
	crt_enabled = bool(cfg.get_value("display", "crt_enabled", crt_enabled))
	monitor = int(cfg.get_value("display", "monitor", monitor))
	pact_unlocked = bool(cfg.get_value("secret", "pact", pact_unlocked))
	seven_unlocked = bool(cfg.get_value("secret", "seven", seven_unlocked))

static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("play", "aim_facing", aim_facing)
	cfg.set_value("play", "melee_step", melee_step)
	cfg.set_value("play", "bot_debug", bot_debug)
	cfg.set_value("display", "custom_cursor", custom_cursor)
	cfg.set_value("display", "crt_enabled", crt_enabled)
	cfg.set_value("display", "monitor", monitor)
	cfg.set_value("secret", "pact", pact_unlocked)
	cfg.set_value("secret", "seven", seven_unlocked)
	cfg.save(PATH)
