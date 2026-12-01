class_name Draft extends RefCounted
## Draft Rounds: what can be bought, what it does, the gold, and the match rules (cycle, creeps, match HP, big rewards).
## Pure data, no nodes.
## Everyone starts as the same Bonker (Bonk + Hook). A build is a Dictionary of item id -> level; ids are "kind:key":
##   w:<FsWeapon id>   replaces the Bonk                    (one at a time)
##   s:<skill id>      replaces Hook; scales with character level
##   u:<FsLoot ult>    the F slot; scales with character level
##   p:<passive>      one equipped trait, bought and swapped independently
##   n:<rune>         up to four sockets, paired by family
##   r:<relic>        one slot, earned from a personal boss
## Old stat IDs remain readable for legacy builds.
## Tune everything in the constants.

const HOOK := "s:hook"                 ## everyone owns it at level 1 until they buy another skill
const BONK := "w:bonk"
const ROUNDHOUSE := "w:roundhouse"
const BONK_RANKS := [[9, 0.40, 95, 0.10], [13, 0.48, 115, 0.14], [17, 0.56, 135, 0.18]]  ## damage, cooldown, reach, windup
const ROUNDHOUSE_RANKS := [[7, 0.60, 82, 0.14], [10, 0.60, 92, 0.14], [13, 0.60, 102, 0.14]]
const NEW_PASSIVES := {
	"quickfinger": {"name": "Quickfinger", "text": "Direct hits steal 4% basic attack speed for 4s, up to 20%.", "props": {}},
	"momentum": {"name": "Momentum", "text": "Consecutive direct hits against the same target grant 7% basic attack speed each, up to 35%. Resets after 3s or when switching targets.", "props": {}},
	"rending": {"name": "Rending", "text": "Deal +2 damage per previous direct hit on the same target, up to +10. Resets after 4s without a hit.", "props": {}},
}
## weapon -> [damage, cooldown] at level 1. The drop versions (FsWeapon.DEFS) are short-lived and far stronger; these
## last the whole match, so they sit near the Bonk's own 22 damage a second.
const WEAPONS := {"slingshot": [8, 0.4], "firecracker": [18, 1.2], "frost_gun": [4, 0.28],
	"boomerang": [14, 1.1], "bomb_launcher": [24, 1.6], "rocket": [30, 1.7], "gatling": [3, 0.15]}
const SKILLS := ["hook", "rebound_shield", "ember_field", "fan_of_knives", "lightning_bolt", "keel_slam", "wild_orb",
	"shadow_rush", "arrow_rain", "rift_bolt", "strike_bolt", "storm_bolt", "cinder_burst", "wildfire",
	"power_shot", "purification", "mirror_torment"]
const RARE_SKILLS := ["ember_field", "lightning_bolt", "keel_slam", "shadow_rush", "strike_bolt", "storm_bolt",
	"cinder_burst", "purification", "power_shot"]
const EPIC_SKILLS := ["arrow_rain", "rift_bolt", "wildfire", "mirror_torment"]
const SKILL_ROLES := {
	"hook": "Pull", "rebound_shield": "Ricochet", "ember_field": "Zone", "fan_of_knives": "Spread",
	"lightning_bolt": "Strike", "keel_slam": "Weaken", "wild_orb": "Blink", "shadow_rush": "Dash",
	"arrow_rain": "Zone", "rift_bolt": "Stun", "strike_bolt": "Burst", "storm_bolt": "Wide strike",
	"cinder_burst": "Burst", "wildfire": "Wide zone", "power_shot": "Charged shot", "purification": "Sustain",
	"mirror_torment": "Curse",
}
const STATS := {
	"hp": {"name": "Tough Hide", "text": "+25 max HP", "mods": {"max_hp": 25}},
	"power": {"name": "Heavy Hands", "text": "+12% damage", "mods": {"damage": 0.12}},
	"swift": {"name": "Light Feet", "text": "+6% move speed", "mods": {"speed": 0.06}},
	"haste": {"name": "Quick Wits", "text": "-8% cooldowns", "mods": {"cooldown": 0.08}},
	"armor": {"name": "Iron Skin", "text": "Take 7% less damage", "mods": {"armor": 0.07}},
}
const RUNES := {
	"heart": {"name": "Heart Rune", "family": "Ward", "text": "+20 combat HP", "mods": {"max_hp": 20}},
	"iron": {"name": "Iron Rune", "family": "Ward", "text": "Take 5% less damage", "mods": {"armor": 0.05}},
	"edge": {"name": "Edge Rune", "family": "Fang", "text": "+2 basic damage", "mods": {"basic": 2}},
	"ember": {"name": "Ember Rune", "family": "Fang", "text": "+2 RMB damage", "mods": {"skill": 2}},
	"wind": {"name": "Wind Rune", "family": "Gale", "text": "+4% move speed", "mods": {"speed": 0.04}},
	"spring": {"name": "Spring Rune", "family": "Gale", "text": "10% shorter dash recharge", "mods": {"dash": 0.10}},
	"keen": {"name": "Keen Rune", "family": "Edge", "text": "+10 percentage points crit chance", "mods": {"crit_chance": 0.10}, "tier": 1},
	"ruin": {"name": "Ruin Rune", "family": "Edge", "text": "+35 percentage points crit damage", "mods": {"crit_damage": 0.35}, "tier": 1},
	"veil": {"name": "Veil Rune", "family": "Slip", "text": "+8 percentage points evasion", "mods": {"evasion": 0.08}, "tier": 1},
	"stride": {"name": "Stride Rune", "family": "Slip", "text": "+5% move speed", "mods": {"speed": 0.05}},
	"venom_needle": {"name": "Venom Needle", "family": "Venom", "text": "Direct hits poison for 2 damage each second for 3s. Poison does not stack or refresh.", "mods": {}, "tier": 1},
	"bitter_vial": {"name": "Bitter Vial", "family": "Venom", "text": "+1 RMB damage", "mods": {"skill": 1}},
	"frost_shard": {"name": "Frost Shard", "family": "Rime", "text": "Direct hits slow by 15% for 1s. Once every 4s per target.", "mods": {}, "tier": 1},
	"winter_seal": {"name": "Winter Seal", "family": "Rime", "text": "+3% move speed", "mods": {"speed": 0.03}},
	"cinder_mark": {"name": "Cinder Mark", "family": "Cinder", "text": "Direct hits add 1 Burn stack, at most once per second per target.", "mods": {}, "tier": 1},
	"ash_seal": {"name": "Ash Seal", "family": "Cinder", "text": "+10 combat HP", "mods": {"max_hp": 10}},
	"bastion": {"name": "Bastion Rune", "family": "Ward", "secondary": "Gale", "tier": 1, "text": "+10 combat HP and 3% damage reduction", "mods": {"max_hp": 10, "armor": 0.03}},
	"bearclaw": {"name": "Bearclaw Rune", "family": "Fang", "secondary": "Edge", "tier": 2, "text": "+1 LMB and +1 RMB damage", "mods": {"basic": 1, "skill": 1}},
	"tailwind": {"name": "Tailwind Rune", "family": "Gale", "secondary": "Slip", "tier": 1, "text": "+2% move speed and 6% shorter dash recharge", "mods": {"speed": 0.02, "dash": 0.06}},
	"lens": {"name": "Focused Lens", "family": "Edge", "secondary": "Gale", "tier": 2, "text": "+4 pp crit chance and +15 pp crit damage", "mods": {"crit_chance": 0.04, "crit_damage": 0.15}},
	"sidestep": {"name": "Sidestep Rune", "family": "Slip", "secondary": "Ward", "tier": 2, "text": "+4 pp evasion and +2% move speed", "mods": {"evasion": 0.04, "speed": 0.02}},
	"viper": {"name": "Viper Heart", "family": "Venom", "secondary": "Fang", "tier": 1, "text": "+15 combat HP", "mods": {"max_hp": 15}},
	"glacial_guard": {"name": "Glacial Guard", "family": "Rime", "secondary": "Gale", "tier": 1, "text": "Take 4% less damage", "mods": {"armor": 0.04}},
	"coal": {"name": "Coal Charm", "family": "Cinder", "secondary": "Fang", "tier": 1, "text": "+2 RMB damage", "mods": {"skill": 2}},
	"bloodstone": {"name": "Bloodstone", "family": "Fang", "secondary": "Ward", "tier": 1, "text": "Heal for 4% of damage dealt.", "mods": {"lifesteal": 0.04}},
	"shock_pin": {"name": "Shock Pin", "family": "Edge", "secondary": "Ward", "tier": 2, "text": "Direct hits have a 6% chance to stun for 0.4s. Once every 5s per target.", "mods": {"stun_chance": 0.06}},
	"quickglass": {"name": "Quickglass", "family": "Gale", "secondary": "Cinder", "tier": 1, "text": "3% shorter LMB and RMB cooldowns.", "mods": {"cooldown": 0.03}},
	"springsteel": {"name": "Springsteel", "family": "Fang", "secondary": "Gale", "tier": 0, "text": "8% shorter LMB cooldown.", "mods": {"basic_cd": 0.08}},
	"quickseal": {"name": "Quickseal", "family": "Rime", "secondary": "Slip", "tier": 0, "text": "9% shorter RMB cooldown.", "mods": {"skill_cd": 0.09}},
	"starcell": {"name": "Starcell", "family": "Cinder", "secondary": "Gale", "tier": 1, "text": "+8% dash recharge reduction.", "mods": {"dash": 0.08}},
}
## Use the highest threshold the build has reached. These totals are in addition to each rune's own stats.
const COMBOS := {
	"Ward": {2: ["25 shield for 12s at round start.", {"ward_hp": 25, "ward_time": 12.0}],
		4: ["35 shield for 12s at round start.", {"ward_hp": 35, "ward_time": 12.0}]},
	"Fang": {2: ["Heal for 8% of damage dealt.", {"lifesteal": 0.08}],
		4: ["Heal for 12% of direct damage dealt.", {"lifesteal": 0.12}]},
	"Gale": {2: ["+6% move speed.", {"speed": 0.06}],
		4: ["+9% move speed.", {"speed": 0.09}]},
	"Edge": {2: ["+5 pp crit chance.", {"crit_chance": 0.05}],
		4: ["+10 pp crit chance and +15 pp crit damage.", {"crit_chance": 0.10, "crit_damage": 0.15}]},
	"Slip": {2: ["+4 pp evasion.", {"evasion": 0.04}],
		4: ["+8 pp evasion.", {"evasion": 0.08}]},
	"Venom": {2: ["Direct hits poison for 3 damage/s for 4s.", {"poison_damage": 3, "poison_ticks": 4}],
		4: ["Direct hits poison for 4 damage/s for 5s.", {"poison_damage": 4, "poison_ticks": 5}]},
	"Rime": {2: ["Direct hits slow by 25% for 1.5s.", {"chill": 0.25, "chill_time": 1.5}],
		4: ["Direct hits slow by 35% for 1.75s.", {"chill": 0.35, "chill_time": 1.75}]},
	"Cinder": {2: ["Direct hits deal 2 damage/s for 3s.", {"cinder_damage": 2}],
		4: ["Direct hits deal 3 damage/s for 3s.", {"cinder_damage": 3}]},
}
const FAMILY_COLORS := {"Ward": Color("#ffd266"), "Fang": Color("#ff8b72"), "Gale": Color("#6fd0ff"),
	"Edge": Color("#f5a968"), "Slip": Color("#bd9aff"), "Venom": Color("#a4f764"), "Rime": Color("#9be9ff"),
	"Cinder": Color("#ff9d53")}
const RUNE_MARKS := {"heart": "HT", "iron": "IR", "edge": "ED", "ember": "EM", "wind": "WN", "spring": "SP",
	"keen": "KN", "ruin": "RN", "veil": "VL", "stride": "ST", "venom_needle": "VN", "bitter_vial": "BV",
	"frost_shard": "FS", "winter_seal": "WS", "cinder_mark": "CM", "ash_seal": "AS", "bastion": "BT",
	"bearclaw": "BC", "tailwind": "TW", "lens": "FL", "sidestep": "SS", "viper": "VH",
	"glacial_guard": "GG", "coal": "CC", "bloodstone": "BS", "shock_pin": "SH", "quickglass": "QG",
	"springsteel": "SL", "quickseal": "QS", "starcell": "SC"}
enum RuneEffect { POISON = 1, CHILL = 2, BURN = 4, STUN = 8 }
const RUNE_HIT_LABELS := {RuneEffect.POISON: "POISONED", RuneEffect.CHILL: "CHILLED", RuneEffect.BURN: "BURNING", RuneEffect.STUN: "SHOCKED"}
const RUNE_HIT_COLORS := {RuneEffect.POISON: Color("#a4f764"), RuneEffect.CHILL: Color("#9be9ff"), RuneEffect.BURN: Color("#ff9d53"), RuneEffect.STUN: Color("#ffd266")}
const POISON_CAUSE := "rune_poison"
const CINDER_CAUSE := "rune_cinder"
const ECHO_SPUR := "r:echo_spur"
const RELAY_CORE := "r:relay_core"
const GRAVITY_SEED := "r:gravity_seed"
const BORROWED_HOUR := "r:borrowed_hour"
const RELICS := {
	"second_wind": {"name": "Second Wind", "text": "Once per encounter, crossing below 30% HP from a surviving hit grants a 15% max HP shield for 12s."},
	"winged_crown": {"name": "Winged Crown", "text": "After each dash, gain 14% move speed for 1.5s."},
	"echo_spur": {"name": "Echo Spur", "text": "Dash to arm once per round. Your next RMB leaves a delayed pulse for 35% of one hit, within 180 px."},
	"relay_core": {"name": "Relay Core", "text": "Your first F each round refunds 40% of your remaining RMB cooldown."},
	"gravity_seed": {"name": "Gravity Seed", "text": "Your first F each round plants a seed at your feet. It pulls foes within 100 px up to 48 px after 0.45s."},
	"borrowed_hour": {"name": "Borrowed Hour", "text": "Shortens the first stun or silence each encounter by 35%."},
}
const VARIANT_TEXT := {"strike_bolt": "A precise bolt: 32 base damage, 60 radius, and a 6s cooldown.",
	"storm_bolt": "A wide strike: 22 damage, 90 base radius, and a 7s cooldown."}
const GROWTH_CAP := 8
const METEOR_STORM := "u:meteor_storm"
## [axis, change per level, optional final cap]. Absent entries hold their base values.
const GROWTH := {
	"bonk": ["damage", 1.0], "roundhouse": ["area", 4.0],
	"slingshot": ["damage", 1.0], "firecracker": ["damage", 1.0], "frost_gun": ["rate", 0.02],
	"boomerang": ["rate", 0.025], "bomb_launcher": ["damage", 1.0], "rocket": ["damage", 2.0],
	"gatling": ["rate", 0.015],
	"hook": ["reach", 20.0], "rebound_shield": ["cooldown", 0.25], "ember_field": ["area", 5.0],
	"fan_of_knives": ["cooldown", 0.2], "lightning_bolt": ["reach", 16.0], "keel_slam": ["cooldown", 0.24],
	"wild_orb": ["cooldown", 0.22], "shadow_rush": ["cooldown", 0.15], "arrow_rain": ["duration", 0.3],
	"rift_bolt": ["damage", 1.0], "strike_bolt": ["damage", 2.0], "storm_bolt": ["area", 4.0, 110.0],
	"cinder_burst": ["damage", 2.0], "wildfire": ["area", 5.0], "power_shot": ["cooldown", 0.2],
	"purification": ["damage", 2.0], "mirror_torment": ["cooldown", 0.3],
	"meteor": ["damage", 3.0], "meteor_storm": ["damage", 2.0], "judgement": ["damage", 2.0], "thunderstorm": ["damage", 1.0],
	"blade_ring": ["damage", 1.0], "smoke_screen": ["duration", 0.25],
	"crosscut": ["reach", 13.0], "scrap_ring": ["area", 5.0], "echo_step": ["duration", 0.23],
	"stone_ridge": ["duration", 0.12], "hush_wave": ["duration", 0.12], "caustic_cloud": ["area", 4.0],
	"cinderheart": ["damage", 4.0], "whiteout": ["area", 7.0], "power_leech": ["reach", 12.0],
}
const BASE_CRIT_DAMAGE := 1.5
const WAVES_PER_LEVEL := 2
const BOSS_EVERY := 10
const MAX_RUNES := 4
const KIND_NAMES := {"w": "Weapon", "s": "Skill", "u": "Ult", "p": "Passive", "x": "Stat", "n": "Rune", "r": "Relic"}
const KIND_COLORS := {"w": Color("#ff9a5f"), "s": Color("#6fd0ff"), "u": Color("#c070ff"), "p": Color("#ffd266"), "x": Color("#9fdc6f"),
	"n": Color("#9fdc6f"), "r": Color("#e8abff")}
const MAX_LEVEL := {"w": 1, "s": 1, "u": 1, "p": 1, "x": 5, "n": 2, "r": 1}
const COSTS := {"s": 10, "u": 14, "p": 10, "x": 6, "n": 6, "r": 0}
const OFFERS := 4
const REROLL_COST := 2
const CAMP_CLEAR_GOLD := 2
const TRAILING_GOLD := 3
const ULT_CHARGE := 100.0
const COOLDOWN_CAP := 0.30
const ARMOR_CAP := 0.35
const SPEED_CAP := 0.20
const DASH_CAP := 0.25
const LIFESTEAL_CAP := 0.15
const TRIAL_RUNES := ["heart", "iron", "edge", "ember", "wind", "spring", "ash_seal", "bastion", "coal", "springsteel", "bloodstone", "quickglass", "starcell"]
const BASE_INCOME := 14
const START_GOLD := 10                 ## what everyone can spend during the very first creep round

# --- three opening camps, then camps on 15, 25, 35, etc., and bosses every tenth round
const MATCH_HP := 100
const CREEP_DEATH_LOSS := 5            ## match HP for dying in a creep round
const LOSS_BASE := 10                  ## match HP a fight takes from everyone but the winner ...
const LOSS_SPREAD := 20                ## ... plus this much scaled by placing (all of it for last place) ...
const LOSS_PER_CYCLE := 10             ## ... plus this much per cycle already played
const OPENING_WAVE := ["grunt", "grunt", "grunt", "grunt"]
const SECOND_CAMP := ["grunt", "grunt", "grunt", "grunt", "archer"]
const LATER_CAMP := ["grunt", "grunt", "grunt", "grunt", "archer", "lancer"]
const CREEP_HP_PER_CYCLE := 1.0        ## creeps gain this share of their health each cycle
const CREEP_DAMAGE := 1.0              ## share of Enemy's own damage numbers in cycle 1 ...
const CREEP_DAMAGE_PER_CYCLE := 0.35   ## ... growing by this each cycle
# --- big rewards after a fight, by tier: 0 lower half, 1 upper half, 2 the winner

static func is_status_damage(cause: String) -> bool:
	return cause in [POISON_CAUSE, CINDER_CAUSE]

static func all_ids() -> Array[String]:
	var out: Array[String] = [BONK, ROUNDHOUSE]
	for k: String in WEAPONS:
		out.append("w:" + k)
	for k: String in SKILLS:
		out.append("s:" + k)
	for k: String in FsLoot.ULTS:
		out.append("u:" + k)
	out.append(METEOR_STORM)
	for k: String in FsLoot.PASSIVES:
		out.append("p:" + k)
	for k: String in DraftMove.DEFS:
		out.append(("u:" if DraftMove.DEFS[k].has("charge") else "s:") + k)
	for k: String in NEW_PASSIVES:
		out.append("p:" + k)
	for k: String in STATS:
		out.append("x:" + k)
	for k: String in RUNES:
		out.append("n:" + k)
	for k: String in RELICS:
		out.append("r:" + k)
	return out

static func kind(id: String) -> String:
	return id.get_slice(":", 0)

static func key(id: String) -> String:
	return id.get_slice(":", 1)

static func title(id: String) -> String:
	if id == BONK:
		return "Bonk"
	if id == ROUNDHOUSE:
		return "Roundhouse"
	match kind(id):
		"w": return FsWeapon.DEFS[key(id)].name
		"s": return Hero.make_skill(key(id)).display_name
		"u": return Hero.make_skill(ult_skill(id)).display_name
		"p": return passive_def(id).name
		"n": return RUNES[key(id)].name
		"r": return RELICS[key(id)].name
	return STATS[key(id)].name

static func ult_skill(id: String) -> String:
	return FsLoot.ULTS.get(key(id), key(id))

static func passive_def(id: String) -> Dictionary:
	return NEW_PASSIVES.get(key(id), FsLoot.PASSIVES.get(key(id), {}))

static func skill_role(id: String) -> String:
	var data: Dictionary = DraftMove.DEFS.get(key(id), {})
	return data.get("role", SKILL_ROLES.get(key(id), ""))

static func has_catalogue_weapon(id: String) -> bool:
	return kind(id) == "w" and WEAPONS.has(key(id))

## Up to two initials for the HUD chip.
static func short_name(id: String) -> String:
	var out := ""
	for word in title(id).split(" ", false):
		out += word[0]
	return out.left(2).to_upper() if out.length() > 1 else title(id).left(2)

static func color(id: String) -> Color:
	if kind(id) == "n":
		return FAMILY_COLORS[RUNES[key(id)].family]
	return KIND_COLORS[kind(id)]

static func describe(id: String) -> String:
	if id == METEOR_STORM:
		return "Rain staggered meteors across the aimed area. Each drop shows its own impact circle."
	if id == "u:meteor":
		return "Drop a meteor on the aimed spot, launching foes. Repeat drops hit the same spot. Each 100% guarantees an extra drop, with the remainder rolled for one more."
	if id == BONK:
		return bonk_rank_description(1)
	if id == ROUNDHOUSE:
		return "Hit every foe in a circle around you. Rank 1 has 7 damage, 82 radius and a 0.60s cooldown."
	if kind(id) in ["s", "u"] and DraftMove.DEFS.has(key(id)):
		return DraftMove.DEFS[key(id)].text
	match kind(id):
		"w":
			var w: Array = WEAPONS[key(id)]
			return "Replaces your attack. %d damage every %.2f s." % w
		"s":
			if EmberField.VARIANTS.has(key(id)):
				var data: Dictionary = EmberField.VARIANTS[key(id)]
				return "%d burst damage, then %d per tick. Slows foes inside its %d radius." % [data.damage, data.tick, int(data.radius)]
			if VARIANT_TEXT.has(key(id)):
				return VARIANT_TEXT[key(id)]
			return Hero.owner_of(key(id)).rmb_text
		"u":
			return FsLoot.ult_text(ult_skill(id))
		"p":
			return passive_def(id).text
		"n":
			var rune: Dictionary = RUNES[key(id)]
			var families := rune_families(id)
			var lines: PackedStringArray = [rune.text]
			if families.size() == 2:
				lines.append("Counts toward both families.")
			for family in families:
				lines.append("%s 2/4: %s" % [family, COMBOS[family][2][0]])
				lines.append("%s 4/4: %s" % [family, COMBOS[family][4][0]])
			return "\n".join(lines)
		"r":
			return RELICS[key(id)].text
	return STATS[key(id)].text

static func bonk_rank_description(rank: int) -> String:
	var stats: Array = BONK_RANKS[clampi(rank, 1, BONK_RANKS.size()) - 1]
	return "%d base damage, %.2fs cooldown, %d reach, %.2fs windup. Every third swing is a finisher." % stats

static func is_trial_rune(id: String) -> bool:
	return key(id) in TRIAL_RUNES

static func cost(id: String) -> int:
	if kind(id) == "w":
		return 10
	return COSTS[kind(id)]

static func max_level(id: String) -> int:
	return MAX_LEVEL[kind(id)]

## The level `build` holds of `id`, 0 when it has none.
static func level_of(build: Dictionary, id: String) -> int:
	if build.has(id):
		return build[id]
	if id == BONK:
		return 1
	return 1 if id == HOOK and owned_of_kind(build, "s") == "" else 0

static func owned_of_kind(build: Dictionary, k: String) -> String:
	for id: String in build:
		if kind(id) == k:
			return id
	return ""

static func runes(build: Dictionary) -> Array[String]:
	var equipped: Array[String] = []
	for id: String in build:
		if kind(id) == "n":
			for copy in int(build[id]):
				equipped.append(id)
	return equipped

static func rune_families(id: String) -> PackedStringArray:
	var rune: Dictionary = RUNES[key(id)]
	var families := PackedStringArray([rune.family])
	if rune.has("secondary"):
		families.append(rune.secondary)
	return families

static func rune_tier(id: String) -> int:
	return RUNES[key(id)].get("tier", 0)

static func rune_mark(id: String) -> String:
	return RUNE_MARKS[key(id)]

static func rune_progress(build: Dictionary) -> Dictionary:
	var progress := {}
	for id: String in runes(build):
		for family: String in rune_families(id):
			progress[family] = int(progress.get(family, 0)) + 1
	return progress

static func rune_combo_score(build: Dictionary) -> int:
	var score := 0
	for count: int in rune_progress(build).values():
		score += 5 if count >= 4 else (2 if count >= 2 else 0)
	return score

static func level_for_round(number: int) -> int:
	return mini(1 + maxi(number - 1, 0) / WAVES_PER_LEVEL, GROWTH_CAP)

static func relic_shield_fraction() -> float:
	return 0.15

static func relic_speed() -> float:
	return 0.14

static func relic_echo_fraction() -> float:
	return 0.35

static func relic_refund() -> float:
	return 0.40

static func relic_pull_radius() -> float:
	return 100.0

static func relic_pull_distance() -> float:
	return 48.0

static func relic_control_reduction() -> float:
	return 0.35

static func can_take(build: Dictionary, id: String) -> bool:
	return level_of(build, id) < max_level(id)

## Default swap keeps the strongest family bonuses available from the purchase.
static func replaces(build: Dictionary, id: String) -> String:
	if kind(id) == "n":
		var equipped := runes(build)
		if equipped.size() < MAX_RUNES:
			return ""
		var best := ""
		var score := -1
		for rune: String in build:
			if rune == id or kind(rune) != "n":
				continue
			var candidate := rune_combo_score(bought(build, id, rune))
			if candidate > score:
				best = rune
				score = candidate
		return best
	if id == BONK:
		var weapon := owned_of_kind(build, "w")
		return weapon if weapon != BONK else ""
	if kind(id) not in ["w", "s", "u", "p", "r"] or level_of(build, id) > 0:
		return ""
	var old := owned_of_kind(build, kind(id))
	if old == "":
		if kind(id) == "s":
			return HOOK
		if kind(id) == "w":
			return BONK
	return old

static func bought(build: Dictionary, id: String, swap := "") -> Dictionary:
	var out := build.duplicate()
	var level := level_of(build, id)
	var old := swap if swap != "" else replaces(build, id)
	if kind(id) == "n" and old != "" and int(out.get(old, 0)) > 1:
		out[old] -= 1
	else:
		out.erase(old)
	out[id] = level + 1
	return out

## Normalize saved builds from before the shared pool and single-rank kit.
static func sanitize(build: Dictionary, allow_legacy_stats := true) -> Dictionary:
	var ids := all_ids()
	var out := {}
	for id: Variant in build:
		if not (id is String and build[id] is int):
			continue
		var item: String = BONK if id == "w:hammer" else id
		if item == "w:meteor":
			if owned_of_kind(build, "u") in ids:
				continue
			item = METEOR_STORM
		if item not in ids:
			continue
		var k := kind(item)
		if not allow_legacy_stats and (k in ["x", "p"] or (k == "n" and not is_trial_rune(item))):
			continue
		if k in ["w", "s", "u", "p", "r"] and owned_of_kind(out, k) != "":
			continue
		var cap := max_level(item)
		if k == "n":
			cap = mini(cap, MAX_RUNES - runes(out).size())
			if cap <= 0:
				continue
		out[item] = clampi(build[id], 1, cap)
	return out

## Every stat the build adds, summed (Player._gear).
static func mods(build: Dictionary) -> Dictionary:
	var out := {}
	for id: String in build:
		if kind(id) not in ["x", "n"]:
			continue
		var m: Dictionary = (RUNES if kind(id) == "n" else STATS)[key(id)].mods
		for stat: String in m:
			out[stat] = out.get(stat, 0.0) + m[stat] * int(build[id])
	var progress := rune_progress(build)
	for family: String in progress:
		var count: int = progress[family]
		if count >= 2:
			var bonus: Dictionary = COMBOS[family][4 if count >= 4 else 2][1]
			for stat: String in bonus:
				out[stat] = out.get(stat, 0.0) + bonus[stat]
	return out

## The fighter a build describes: the Bonker with its skill, ult and passives written onto a fresh copy.
static func hero_for(build: Dictionary, character_level := 1) -> Hero:
	var h := Hero.bonker().duplicate() as Hero
	var basic: Array = BONK_RANKS[clampi(level_of(build, BONK), 1, BONK_RANKS.size()) - 1]
	h.basic_damage = basic[0]
	h.basic_cd = basic[1]
	h.attack_range = basic[2]
	h.windup = basic[3]
	if build.has(ROUNDHOUSE):
		var ring: Array = ROUNDHOUSE_RANKS[clampi(level_of(build, ROUNDHOUSE), 1, ROUNDHOUSE_RANKS.size()) - 1]
		h.basic_name = "Roundhouse"
		h.basic_damage = ring[0]
		h.basic_cd = ring[1]
		h.attack_range = ring[2] + growth_levels(character_level) * float(GROWTH.roundhouse[1])
		h.windup = ring[3]
		h.arc_angle = TAU
		h.combo = false
	var names: PackedStringArray = []
	var texts: PackedStringArray = []
	for id: String in build:
		match kind(id):
			"s":
				var skill_owner := Hero.owner_of(key(id))
				h.rmb_skill = key(id)
				var variant := DraftMove.DEFS.has(key(id)) or VARIANT_TEXT.has(key(id)) or EmberField.VARIANTS.has(key(id))
				h.rmb_cd = Hero.make_skill(key(id)).cooldown if variant else skill_owner.rmb_cd
				h.rmb_text = describe(id)
			"u":
				var skill := ult_skill(id)
				h.ult_skill = skill
				h.ult_text = describe(id)
				h.ult_cost = ULT_CHARGE
			"p":
				var d := passive_def(id)
				for field: String in d.props:
					h.set(field, d.props[field])
				names.append(d.name)
				texts.append("%s: %s" % [d.name, d.text])
	h.passive_name = " + ".join(names)
	h.passive_text = "\n".join(texts)
	var bonuses := mods(build)
	h.lifesteal = minf(h.lifesteal + float(bonuses.get("lifesteal", 0.0)), LIFESTEAL_CAP)
	h.taken_mult *= 1.0 - minf(bonuses.get("armor", 0.0), ARMOR_CAP)
	return h

static func growth_levels(character_level: int) -> int:
	var level := clampi(character_level, 1, GROWTH_CAP)
	return level - 1

static func cooldown_factor(bonuses: Dictionary, slot: String) -> float:
	return 1.0 if slot == "ult_cd" else 1.0 - minf(float(bonuses.get("cooldown", 0.0)) + float(bonuses.get(slot, 0.0)), COOLDOWN_CAP)

static func weapon_values(id: String, _rank: int, character_level: int) -> Vector2:
	var base: Array = WEAPONS[key(id)]
	var growth: Array = GROWTH.get(key(id), ["", 0.0])
	var gain := float(growth[1]) * growth_levels(character_level)
	var damage: float = float(base[0])
	var cooldown: float = float(base[1])
	if growth[0] == "damage":
		damage += gain
	elif growth[0] == "rate":
		cooldown *= 1.0 - gain
	return Vector2(damage, cooldown)

## The kit of hero_for(build), with each equipped move's own automatic growth.
static func kit_for(h: Hero, build: Dictionary, character_level := 1) -> Array[Spell]:
	var kit := h.make_kit()
	if not build.has(ROUNDHOUSE):
		_apply_growth(kit[0], "bonk", character_level)
	_apply_growth(kit[1], h.rmb_skill, character_level)
	if kit.size() > 2:
		_apply_growth(kit[2], h.ult_skill, character_level)
	return kit

static func _apply_growth(spell: Spell, skill_id: String, character_level: int) -> void:
	var growth: Array = GROWTH.get(skill_id, [])
	if growth.is_empty():
		return
	var steps := growth_levels(character_level)
	var change := float(growth[1]) * steps
	match growth[0]:
		"damage":
			spell.damage += int(change)
		"cooldown":
			spell.cooldown = maxf(spell.cooldown - change, 0.5)
		"reach":
			if spell is Hook or spell is LightningBolt or spell is DraftMove:
				spell.cast_range += change
		"area":
			if spell is EmberField or spell is LightningBolt or spell is DraftMove:
				spell.hit_radius += change
				if growth.size() > 2:
					spell.hit_radius = minf(spell.hit_radius, growth[2])
		"duration":
			if spell is ArrowRain or spell is SmokeScreen or spell is DraftMove:
				spell.duration += change

static func growth_text(id: String) -> String:
	var skill_id := ult_skill(id) if kind(id) == "u" else key(id)
	var growth: Array = GROWTH.get(skill_id, [])
	if growth.is_empty():
		return "Fixed stats"
	var delta := float(growth[1])
	match growth[0]:
		"reach": return "+%d reach / Lv" % int(delta)
		"area": return "+%d radius / Lv" % int(delta)
		"duration": return "+%.2fs duration / Lv" % delta
		"cooldown": return "−%.2fs CD / Lv" % delta
		"rate": return "−%.1f%% CD / Lv" % (delta * 100.0)
	return "+%d %s / Lv" % [int(delta), "dmg and healing" if skill_id == "purification" else "dmg"]

static func skill_preview(id: String, level: int, build: Dictionary) -> String:
	var next := bought(build, id) if can_take(build, id) else build
	var h := hero_for(next, level)
	var bonuses := mods(next)
	if kind(id) == "u":
		return "%d charge · %s" % [ceili(h.ult_cost), growth_text(id)]
	var kit := kit_for(h, next, level)
	if kind(id) == "w":
		var basic := Vector2(kit[0].damage, kit[0].cooldown)
		if has_catalogue_weapon(id):
			basic = weapon_values(id, level_of(next, id), level)
		basic.x += bonuses.get("basic", 0.0)
		return "%d dmg  ·  %.2fs CD  ·  %s" % [roundi(basic.x), basic.y * cooldown_factor(bonuses, "basic_cd"), growth_text(id)]
	var spell := kit[1]
	var bits: PackedStringArray = [skill_role(id), "%.1fs CD" % (spell.cooldown * cooldown_factor(bonuses, "skill_cd"))]
	var axis: String = GROWTH.get(key(id), [""])[0]
	match axis:
		"reach": bits.append("%d reach" % int(spell.get("cast_range")))
		"area": bits.append("%d radius" % int(spell.get("hit_radius")))
		"duration": bits.append("%.1fs duration" % float(spell.get("duration")))
		"damage":
			if spell is EmberField or spell is LightningBolt or spell is DraftMove:
				bits.append("%d dmg" % (spell.damage + int(bonuses.get("skill", 0))))
	bits.append(growth_text(id))
	return "  ·  ".join(bits)

static func cycle_of(number: int) -> int:
	return maxi(number - 1, 0) / BOSS_EVERY + 1

static func is_boss(number: int) -> bool:
	return number > 0 and number % BOSS_EVERY == 0

static func is_camp(number: int) -> bool:
	return number in [1, 2, 3] or (number >= 15 and number % BOSS_EVERY == 5)

static func is_fight(number: int) -> bool:
	return number > 0 and not is_camp(number) and not is_boss(number)

static func creep_wave(number: int) -> Array:
	if is_boss(number):
		return ["boss"]
	var waves := [OPENING_WAVE, SECOND_CAMP, LATER_CAMP]
	var wave: Array = waves[clampi(number - 1, 0, 2)].duplicate()
	for i in mini(cycle_of(number) - 1, 4):
		wave.append("grunt")
	return wave

static func creep_hp_mult(number: int) -> float:
	if is_boss(number):
		return 0.75 + 0.45 * (cycle_of(number) - 1)
	return 1.0 + CREEP_HP_PER_CYCLE * (cycle_of(number) - 1)

static func creep_damage_mult(number: int) -> float:
	return CREEP_DAMAGE + CREEP_DAMAGE_PER_CYCLE * (cycle_of(number) - 1)

## Match HP a fight takes for finishing `place` (1 = winner) of `sides` in `cycle`.
static func fight_loss(place: int, sides: int, cycle: int) -> int:
	if place <= 1:
		return 0
	return LOSS_BASE + roundi(LOSS_SPREAD * float(place - 1) / maxi(sides - 1, 1)) + LOSS_PER_CYCLE * (cycle - 1)

static func settle(before: Dictionary, losses: Dictionary) -> Dictionary:
	var out := {}
	var best := 0
	var anyone := false
	for id: int in before:
		out[id] = before[id] - int(losses.get(id, 0))
		anyone = anyone or out[id] > 0
		if best == 0 or out[id] > out[best] or (out[id] == out[best] and before[id] > before[best]):
			best = id
	if not anyone and best != 0:
		out[best] = 1
	return out

## Finishing places of those who went out between `before` and `after` (peer -> place; the survivors take 1, 2, ...).
## Of those going out together, the one less far below zero, then the one who had more HP, places higher.
static func placings(before: Dictionary, after: Dictionary) -> Dictionary:
	var gone: Array = after.keys().filter(func(id: int) -> bool: return after[id] <= 0)
	gone.sort_custom(func(a: int, b: int) -> bool: return after[a] > after[b] if after[a] != after[b] else before[a] > before[b])
	var out := {}
	for i in gone.size():
		out[gone[i]] = after.size() - gone.size() + 1 + i
	return out

static func skill_tier(id: String) -> int:
	if DraftMove.DEFS.has(key(id)):
		return DraftMove.DEFS[key(id)].tier
	if kind(id) == "u" or key(id) in EPIC_SKILLS:
		return PvpPickup.Tier.EPIC
	return PvpPickup.Tier.RARE if key(id) in RARE_SKILLS else PvpPickup.Tier.COMMON

class RuneStatus extends RefCounted:
	var poison_ticks := 0
	var chill_left := 0.0
	var _poison_tick_in := 0.0
	var _poison_damage := 0
	var _poison_source: Node
	var _dot_cause := POISON_CAUSE
	var _chill_cooldown := 0.0
	var _burn_cooldown := 0.0
	var _stun_cooldown := 0.0
	var _rending := {}
	var _siphon_left := 0.0
	var _siphon_stacks := 0

	func siphoned_rate() -> float:
		return _siphon_stacks * 0.04 if _siphon_left > 0.0 else 0.0

	func mark_hit(source: Node, passive: String) -> int:
		if passive == "rending":
			var key := source.get_instance_id()
			var mark: Vector2 = _rending.get(key, Vector2.ZERO)
			_rending[key] = Vector2(minf(mark.x + 1.0, 5.0), 4.0)
			return int(mark.x) * 2
		return 0

	func apply_hit(target: Node2D, source: Node, build: Dictionary, bonuses: Dictionary) -> int:
		var applied := 0
		if build.has("p:quickfinger"):
			if _siphon_left <= 0.0:
				_siphon_stacks = 0
			_siphon_left = 4.0
			_siphon_stacks = mini(_siphon_stacks + 1, 5)
		var cinder := int(bonuses.get("cinder_damage", 0))
		var poison_damage := int(bonuses.get("poison_damage", 2 if build.has("n:venom_needle") else 0))
		if poison_ticks == 0 and (cinder > 0 or poison_damage > 0):
			_dot_cause = CINDER_CAUSE if cinder > 0 else POISON_CAUSE
			poison_ticks = 3 if cinder > 0 else int(bonuses.get("poison_ticks", 3))
			_poison_damage = cinder if cinder > 0 else poison_damage
			_poison_tick_in = 1.0
			_poison_source = source
			applied |= RuneEffect.BURN if cinder > 0 else RuneEffect.POISON
		var chill := float(bonuses.get("chill", 0.15 if build.has("n:frost_shard") else 0.0))
		if _chill_cooldown <= 0.0 and chill > 0.0:
			chill_left = float(bonuses.get("chill_time", 1.0))
			_chill_cooldown = 4.0
			target.apply_slow(1.0 - chill, chill_left)
			applied |= RuneEffect.CHILL
		var stacks := int(bonuses.get("burn_stacks", 1 if build.has("n:cinder_mark") else 0))
		if _burn_cooldown <= 0.0 and stacks > 0:
			_burn_cooldown = 1.0
			target.add_burn(stacks, source)
			applied |= RuneEffect.BURN
		var stun_chance := float(bonuses.get("stun_chance", 0.0))
		if _stun_cooldown <= 0.0 and stun_chance > 0.0 and randf() < stun_chance:
			_stun_cooldown = 5.0
			applied |= RuneEffect.STUN
		return applied

	func tick(target: Node2D, delta: float) -> void:
		chill_left = maxf(chill_left - delta, 0.0)
		_chill_cooldown = maxf(_chill_cooldown - delta, 0.0)
		_burn_cooldown = maxf(_burn_cooldown - delta, 0.0)
		_stun_cooldown = maxf(_stun_cooldown - delta, 0.0)
		_siphon_left = maxf(_siphon_left - delta, 0.0)
		for key in _rending.keys():
			var mark: Vector2 = _rending[key]
			mark.y -= delta
			if mark.y <= 0.0:
				_rending.erase(key)
			else:
				_rending[key] = mark
		if poison_ticks <= 0:
			return
		_poison_tick_in -= delta
		while poison_ticks > 0 and _poison_tick_in <= 0.0 and not target.down:
			poison_ticks -= 1
			_poison_tick_in += 1.0
			var source := _poison_source if is_instance_valid(_poison_source) else null
			target.take_damage(_poison_damage, target.global_position, true, source, _dot_cause)

class TetherPower extends RefCounted:
	var _sources := {}

	func set_power(power: float, seconds: float, source: Node) -> void:
		_sources[source.get_instance_id()] = Vector2(power, seconds)

	func multiplier() -> float:
		var change := 0.0
		for status: Vector2 in _sources.values():
			change += status.x
		return clampf(1.0 + change, 0.55, 1.45)

	func tick(delta: float) -> void:
		for key in _sources.keys():
			var status: Vector2 = _sources[key]
			status.y -= delta
			if status.y <= 0.0:
				_sources.erase(key)
			else:
				_sources[key] = status

## One player's money, build and shelf.
class Shop extends RefCounted:
	var gold := 0
	var build := {}
	var offers: Array[String] = []     ## "" = sold
	var locked: Array[String] = []     ## offers kept through rerolls and into later shops, until bought or unlocked
	var rewards: Array[Dictionary] = []   ## reserved boss relic offers
	var rng := RandomNumberGenerator.new()

	## Affordable, and at least one card is not locked.
	func can_reroll() -> bool:
		return gold >= Draft.REROLL_COST and offers.any(func(id: String) -> bool: return id == "" or id not in locked)

	func take_reward(i: int) -> bool:
		if i < 0 or i >= rewards.size():
			return false
		var id: String = rewards[i].id
		if not Draft.can_take(build, id):
			return false
		build = Draft.bought(build, id)
		rewards.clear()
		return true

	func can_buy(i: int) -> bool:
		return i >= 0 and i < offers.size() and offers[i] != "" and gold >= Draft.cost(offers[i]) and Draft.can_take(build, offers[i])

	func buy(i: int, swap := "") -> bool:
		if not can_buy(i):
			return false
		if swap != "" and (Draft.kind(offers[i]) != "n" or swap == offers[i] or swap not in Draft.runes(build) or Draft.runes(build).size() < Draft.MAX_RUNES):
			return false
		gold -= Draft.cost(offers[i])
		build = Draft.bought(build, offers[i], swap)
		locked.erase(offers[i])
		offers[i] = ""
		return true

	func _bot_score(id: String) -> float:
		if Draft.kind(id) == "r":
			return 5.0 + rng.randf() if Draft.owned_of_kind(build, "r").is_empty() else 0.0
		if Draft.kind(id) == "n":
			var gain := Draft.rune_combo_score(Draft.bought(build, id)) - Draft.rune_combo_score(build)
			if Draft.runes(build).size() >= Draft.MAX_RUNES:
				return 4.5 if gain > 0 else 0.0
			return 4.5 if gain > 0 else 2.0
		if build.has(id):
			return 5.0
		if Draft.replaces(build, id) not in ["", Draft.HOOK]:
			return 0.0
		return {"w": 4.0, "u": 3.5, "s": 2.0, "p": 1.5}[Draft.kind(id)] + rng.randf()
