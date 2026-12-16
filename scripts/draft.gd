class_name Draft extends RefCounted
## Draft Rounds: what can be bought, what it does, the gold, and the match rules (cycle, creeps, match HP, big rewards).
## Pure data, no nodes.
## Everyone starts as the same Bonker (Bonk + Hook). A build is a Dictionary of item id -> level; ids are "kind:key":
##   w:<FsWeapon id>   replaces the Bonk for good           (one at a time, levels 1-3)
##   s:<skill id>      replaces the Hook on RMB             (one at a time, levels 1-3; the Hook itself can be levelled)
##   u:<FsLoot ult>    the F slot, charged by damage        (one at a time, levels 1-3)
##   p:<FsLoot passive>                                     (up to MAX_PASSIVES)
##   x:<stat>          stackable stats                      (levels 1-5)
## Buying something you own raises its level (as in Brotato). Player.apply_build turns a build into a fighter.
## Tune everything in the constants.

const HOOK := "s:hook"                 ## everyone owns it at level 1 until they buy another skill
## weapon -> [damage, cooldown] at level 1. The drop versions (FsWeapon.DEFS) are short-lived and far stronger; these
## last the whole match, so they sit near the Bonk's own 22 damage a second.
const WEAPONS := {"slingshot": [8, 0.4], "firecracker": [18, 1.2], "hammer": [26, 0.85], "frost_gun": [4, 0.28],
	"boomerang": [14, 1.1], "bomb_launcher": [24, 1.6], "rocket": [30, 1.7], "meteor": [16, 4.0], "gatling": [3, 0.15]}
const SKILLS := ["hook", "rebound_shield", "ember_field", "fan_of_knives", "lightning_bolt", "keel_slam", "wild_orb",
	"shadow_rush", "arrow_rain", "rift_bolt"]
const STATS := {
	"hp": {"name": "Tough Hide", "text": "+25 max HP", "mods": {"max_hp": 25}},
	"power": {"name": "Heavy Hands", "text": "+12% damage", "mods": {"damage": 0.12}},
	"swift": {"name": "Light Feet", "text": "+6% move speed", "mods": {"speed": 0.06}},
	"haste": {"name": "Quick Wits", "text": "-8% cooldowns", "mods": {"cooldown": 0.08}},
	"armor": {"name": "Iron Skin", "text": "Take 7% less damage", "mods": {"armor": 0.07}},
}
const KIND_NAMES := {"w": "Weapon", "s": "Skill", "u": "Ult", "p": "Passive", "x": "Stat"}
const KIND_COLORS := {"w": Color("#ff9a5f"), "s": Color("#6fd0ff"), "u": Color("#c070ff"), "p": Color("#ffd266"), "x": Color("#9fdc6f")}
const MAX_LEVEL := {"w": 3, "s": 3, "u": 3, "p": 1, "x": 5}
const COSTS := {"s": 10, "u": 14, "p": 10, "x": 6}
const WEAPON_COSTS := [10, 13, 16]     ## by PvpPickup tier
const ROLL_WEIGHTS := {"w": 1.0, "s": 0.8, "u": 0.6, "p": 0.8, "x": 2.0}
const OWNED_WEIGHT := 3.0              ## things you own show up more, so a build can be levelled
const MAX_PASSIVES := 3
const LEVEL_DAMAGE := [1.0, 1.35, 1.75]
const LEVEL_COOLDOWN := [1.0, 0.9, 0.8]
const LEVEL_ULT_COST := [1.0, 0.85, 0.7]
const OFFERS := 4
const REROLL_COST := 2
const BASE_INCOME := 14
const KILL_GOLD := 3
const WIN_GOLD := 4
const COMEBACK_GOLD := 2               ## per place behind the leader, up to COMEBACK_PLACES
const COMEBACK_PLACES := 4
const INTEREST_PER := 5                ## +1 gold per this much saved ...
const INTEREST_MAX := 3                ## ... up to this much (as in auto battlers)
const START_GOLD := 10                 ## what everyone can spend during the very first creep round

# --- the match: a cycle is CREEP_ROUNDS creep rounds, then one fight
const MATCH_HP := 100
const CREEP_ROUNDS := 4
const CREEP_DEATH_LOSS := 5            ## match HP for dying in a creep round
const LOSS_BASE := 10                  ## match HP a fight takes from everyone but the winner ...
const LOSS_SPREAD := 20                ## ... plus this much scaled by placing (all of it for last place) ...
const LOSS_PER_CYCLE := 10             ## ... plus this much per cycle already played
const CREEP_WAVES := [["grunt", "grunt", "grunt", "grunt"], ["grunt", "grunt", "grunt", "grunt", "archer"],
	["grunt", "grunt", "grunt", "grunt", "archer", "lancer"],
	["grunt", "grunt", "grunt", "grunt", "archer", "archer", "lancer"]]   ## each player's creeps in creep round 1, 2, 3, 4
const CREEP_EXTRA_PER_CYCLE := 2       ## every wave gains this many grunts for each cycle already played ...
const CREEP_EXTRA_MAX := 4             ## ... up to this many
const CREEP_HP_BASE := 1.5             ## creeps take more hits, so each level visibly saves one (docs/game_feel_pace.md)
const CREEP_HP_PER_CYCLE := 1.0        ## creeps gain this share of their health each cycle
const CREEP_DAMAGE := 1.0              ## share of Enemy's own damage numbers in cycle 1 ...
const CREEP_DAMAGE_PER_CYCLE := 0.35   ## ... growing by this each cycle
const CREEP_GOLD := {"grunt": 2, "archer": 2, "lancer": 3, "boss": 20}
const CREEP_INCOME := 5                ## paid to everyone after a creep round
# --- big rewards after a fight, by tier: 0 lower half, 1 upper half, 2 the winner
const REWARD_CHOICES := 3
const REWARD_GOLD := [18, 26, 36]
const REWARD_LEVELS := [1, 2, 2]       ## free levels of a weapon, skill, ult or passive (a passive has one level)
const REWARD_STAT_LEVELS := [2, 3, 4]

static func all_ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in WEAPONS:
		out.append("w:" + k)
	for k: String in SKILLS:
		out.append("s:" + k)
	for k: String in FsLoot.ULTS:
		out.append("u:" + k)
	for k: String in FsLoot.PASSIVES:
		out.append("p:" + k)
	for k: String in STATS:
		out.append("x:" + k)
	return out

static func kind(id: String) -> String:
	return id.get_slice(":", 0)

static func key(id: String) -> String:
	return id.get_slice(":", 1)

static func title(id: String) -> String:
	match kind(id):
		"w": return FsWeapon.DEFS[key(id)].name
		"s": return Hero.make_skill(key(id)).display_name
		"u": return Hero.make_skill(FsLoot.ULTS[key(id)]).display_name
		"p": return FsLoot.PASSIVES[key(id)].name
	return STATS[key(id)].name

## Up to two initials for the HUD chip.
static func short_name(id: String) -> String:
	var out := ""
	for word in title(id).split(" ", false):
		out += word[0]
	return out.left(2).to_upper() if out.length() > 1 else title(id).left(2)

static func color(id: String) -> Color:
	return KIND_COLORS[kind(id)]

static func describe(id: String) -> String:
	match kind(id):
		"w":
			var w: Array = WEAPONS[key(id)]
			return "Replaces your attack. %d damage every %.2f s." % w
		"s":
			return Hero.owner_of(key(id)).rmb_text
		"u":
			return FsLoot.ult_text(FsLoot.ULTS[key(id)])
		"p":
			return FsLoot.PASSIVES[key(id)].text
	return STATS[key(id)].text

static func cost(id: String) -> int:
	if kind(id) == "w":
		return WEAPON_COSTS[PvpPickup.tier_of(key(id))]
	return COSTS[kind(id)]

static func max_level(id: String) -> int:
	return MAX_LEVEL[kind(id)]

## The level `build` holds of `id`, 0 when it has none.
static func level_of(build: Dictionary, id: String) -> int:
	if build.has(id):
		return build[id]
	return 1 if id == HOOK and owned_of_kind(build, "s") == "" else 0

static func owned_of_kind(build: Dictionary, k: String) -> String:
	for id: String in build:
		if kind(id) == k:
			return id
	return ""

static func passive_count(build: Dictionary) -> int:
	return build.keys().filter(func(id: String) -> bool: return kind(id) == "p").size()

static func can_take(build: Dictionary, id: String) -> bool:
	if level_of(build, id) >= max_level(id):
		return false
	return kind(id) != "p" or passive_count(build) < MAX_PASSIVES

## The item buying `id` would throw away (one weapon, one skill, one ult), or "".
static func replaces(build: Dictionary, id: String) -> String:
	if kind(id) not in ["w", "s", "u"] or level_of(build, id) > 0:
		return ""
	var old := owned_of_kind(build, kind(id))
	return HOOK if old == "" and kind(id) == "s" else old

static func bought(build: Dictionary, id: String) -> Dictionary:
	var out := build.duplicate()
	var level := level_of(build, id)
	out.erase(replaces(build, id))
	out[id] = level + 1
	return out

## A build from another peer, cut down to what a shop could have sold.
static func sanitize(build: Dictionary) -> Dictionary:
	var ids := all_ids()
	var out := {}
	for id: Variant in build:
		if not (id is String and id in ids and build[id] is int):
			continue
		var k := kind(id)
		if k in ["w", "s", "u"] and owned_of_kind(out, k) != "":
			continue
		if k == "p" and passive_count(out) >= MAX_PASSIVES:
			continue
		out[id] = clampi(build[id], 1, max_level(id))
	return out

## Every stat the build adds, summed (Player._gear).
static func mods(build: Dictionary) -> Dictionary:
	var out := {}
	for id: String in build:
		if kind(id) != "x":
			continue
		var m: Dictionary = STATS[key(id)].mods
		for stat: String in m:
			out[stat] = out.get(stat, 0.0) + m[stat] * int(build[id])
	return out

## The fighter a build describes: the Bonker with its skill, ult and passives written onto a fresh copy.
static func hero_for(build: Dictionary) -> Hero:
	var h := Hero.bonker().duplicate() as Hero
	var names: PackedStringArray = []
	var texts: PackedStringArray = []
	for id: String in build:
		match kind(id):
			"s":
				var skill_owner := Hero.owner_of(key(id))
				h.rmb_skill = key(id)
				h.rmb_cd = skill_owner.rmb_cd
				h.rmb_text = skill_owner.rmb_text
			"u":
				var skill: String = FsLoot.ULTS[key(id)]
				h.ult_skill = skill
				h.ult_text = FsLoot.ult_text(skill)
				h.ult_cost = Hero.owner_of(skill).ult_cost * LEVEL_ULT_COST[build[id] - 1]
			"p":
				var d: Dictionary = FsLoot.PASSIVES[key(id)]
				for field: String in d.props:
					h.set(field, d.props[field])
				names.append(d.name)
				texts.append("%s: %s" % [d.name, d.text])
	h.passive_name = " + ".join(names)
	h.passive_text = "\n".join(texts)
	h.taken_mult *= maxf(1.0 - mods(build).get("armor", 0.0), 0.4)
	return h

## The kit of hero_for(build), with each skill's level on its damage and cooldown.
static func kit_for(h: Hero, build: Dictionary) -> Array[Spell]:
	var kit := h.make_kit()
	var skill := owned_of_kind(build, "s")
	var slots := {1: level_of(build, skill if skill != "" else HOOK), 2: level_of(build, owned_of_kind(build, "u"))}
	for slot: int in slots:
		var level: int = slots[slot]
		if slot < kit.size() and level > 1:
			kit[slot].damage = roundi(kit[slot].damage * LEVEL_DAMAGE[level - 1])
			kit[slot].cooldown *= LEVEL_COOLDOWN[level - 1]
	return kit

## Gold for one round: `place` is the standing after it (0 = leader).
static func income(kills: int, won: bool, place: int) -> int:
	return BASE_INCOME + kills * KILL_GOLD + (WIN_GOLD if won else 0) + mini(place, COMEBACK_PLACES) * COMEBACK_GOLD

## Gold for a creep round on top of what the creeps paid: `place` is the standing by match HP (0 = leader).
static func creep_income(place: int) -> int:
	return CREEP_INCOME + mini(place, COMEBACK_PLACES) * COMEBACK_GOLD

# --- the match rules. Rounds count from 1.

static func cycle_of(number: int) -> int:
	return (number - 1) / (CREEP_ROUNDS + 1) + 1

## 1..CREEP_ROUNDS are the creep rounds of a cycle, CREEP_ROUNDS + 1 is its fight.
static func step_of(number: int) -> int:
	return (number - 1) % (CREEP_ROUNDS + 1) + 1

static func is_fight(number: int) -> bool:
	return step_of(number) > CREEP_ROUNDS

static func creep_wave(number: int) -> Array:
	var wave: Array = CREEP_WAVES[mini(step_of(number), CREEP_WAVES.size()) - 1].duplicate()
	for i in mini(CREEP_EXTRA_PER_CYCLE * (cycle_of(number) - 1), CREEP_EXTRA_MAX):
		wave.append("grunt")
	return wave

static func creep_hp_mult(number: int) -> float:
	return CREEP_HP_BASE * (1.0 + CREEP_HP_PER_CYCLE * (cycle_of(number) - 1))

static func creep_damage_mult(number: int) -> float:
	return CREEP_DAMAGE + CREEP_DAMAGE_PER_CYCLE * (cycle_of(number) - 1)

## Match HP a fight takes for finishing `place` (1 = winner) of `sides` in `cycle`.
static func fight_loss(place: int, sides: int, cycle: int) -> int:
	if place <= 1:
		return 0
	return LOSS_BASE + roundi(LOSS_SPREAD * float(place - 1) / maxi(sides - 1, 1)) + LOSS_PER_CYCLE * (cycle - 1)

static func reward_tier(place: int, sides: int) -> int:
	if place <= 1:
		return 2
	return 1 if place <= ceili(sides / 2.0) else 0

## Match HP after `losses` (peer -> amount) come off `before` (peer -> HP, those still in). Somebody always survives: if
## everyone would go out together, the one best off stays on 1 HP.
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

static func interest(gold: int) -> int:
	return mini(gold / INTEREST_PER, INTEREST_MAX)

## One player's money, build and shelf.
class Shop extends RefCounted:
	var gold := 0
	var build := {}
	var offers: Array[String] = []     ## "" = sold
	var locked: Array[String] = []     ## offers kept through rerolls and into later shops, until bought or unlocked
	var rewards: Array[Dictionary] = []   ## the pending big reward: {id, levels} or {id: "", gold}; empty = none
	var rng := RandomNumberGenerator.new()

	## A new shelf. Locked offers that are still buyable stay in their places; the rest is new.
	func roll() -> void:
		var next: Array[String] = []
		for i in Draft.OFFERS:
			var id := offers[i] if i < offers.size() else ""
			next.append(id if id in locked and Draft.can_take(build, id) else "")
		for i in next.size():
			if next[i] == "":
				next[i] = _random_id(["w", "s", "u", "p", "x"], next)
		locked.assign(locked.filter(func(id: String) -> bool: return id in next))
		offers = next

	func toggle_lock(i: int) -> void:
		if i < 0 or i >= offers.size() or offers[i] == "":
			return
		if offers[i] in locked:
			locked.erase(offers[i])
		else:
			locked.append(offers[i])

	## Affordable, and at least one card is not locked.
	func can_reroll() -> bool:
		return gold >= Draft.REROLL_COST and offers.any(func(id: String) -> bool: return id == "" or id not in locked)

	## A weighted random item of one of `kinds` that this build can still take and is not in `skip`; "" when none is left.
	func _random_id(kinds: Array, skip: Array) -> String:
		var pool: Array[String] = []
		var weights: Array[float] = []
		var total := 0.0
		for id in Draft.all_ids():
			if Draft.kind(id) in kinds and Draft.can_take(build, id) and id not in skip:
				var weight: float = Draft.ROLL_WEIGHTS[Draft.kind(id)] * (Draft.OWNED_WEIGHT if build.has(id) else 1.0)
				pool.append(id)
				weights.append(weight)
				total += weight
		var x := rng.randf() * total
		for i in weights.size():
			x -= weights[i]
			if x < 0.0:
				return pool[i]
		return "" if pool.is_empty() else pool[-1]

	## The choice after a fight: an item, a stat boost or a pile of gold, bigger for a better `tier`.
	func offer_rewards(tier: int) -> void:
		var t := clampi(tier, 0, Draft.REWARD_GOLD.size() - 1)
		rewards.clear()
		for group: Array in [[["w", "s", "u", "p"], Draft.REWARD_LEVELS[t]], [["x"], Draft.REWARD_STAT_LEVELS[t]]]:
			var id := _random_id(group[0], [])
			if id != "":
				rewards.append({"id": id, "levels": mini(group[1], Draft.max_level(id) - Draft.level_of(build, id))})
		while rewards.size() < Draft.REWARD_CHOICES:
			rewards.append({"id": "", "gold": Draft.REWARD_GOLD[t]})

	func take_reward(i: int) -> bool:
		if i < 0 or i >= rewards.size():
			return false
		var r := rewards[i]
		gold += int(r.get("gold", 0))
		for n in int(r.get("levels", 0)):
			if Draft.can_take(build, r.id):
				build = Draft.bought(build, r.id)
		rewards.clear()
		return true

	## A bot's pick, and what a player who let the clock run out gets: an upgrade over gold, never losing a weapon.
	func auto_reward() -> void:
		var best := -1
		var best_score := -1.0
		for i in rewards.size():
			var score: float = 2.5 if rewards[i].id == "" else _bot_score(rewards[i].id) * rewards[i].levels
			if score > best_score:
				best = i
				best_score = score
		take_reward(best)

	## Interest on what was saved, then the round's income, then a new shelf.
	func payday(amount: int) -> void:
		gold += Draft.interest(gold) + amount
		roll()

	func can_buy(i: int) -> bool:
		return i >= 0 and i < offers.size() and offers[i] != "" and gold >= Draft.cost(offers[i]) and Draft.can_take(build, offers[i])

	func buy(i: int) -> bool:
		if not can_buy(i):
			return false
		gold -= Draft.cost(offers[i])
		build = Draft.bought(build, offers[i])
		locked.erase(offers[i])
		offers[i] = ""
		return true

	func reroll() -> bool:
		if not can_reroll():
			return false
		gold -= Draft.REROLL_COST
		roll()
		return true

	## A bot's whole turn: level what it has, fill empty slots, never throw a weapon, skill or ult away, reroll when rich.
	func auto_buy() -> void:
		for attempt in 3:
			while true:
				var best := -1
				var best_score := 0.0
				for i in offers.size():
					if can_buy(i):
						var score := _bot_score(offers[i])
						if score > best_score:
							best = i
							best_score = score
				if best < 0:
					break
				buy(best)
			if gold < Draft.REROLL_COST + 12 or not reroll():
				return

	func _bot_score(id: String) -> float:
		if build.has(id):
			return 5.0
		if Draft.replaces(build, id) not in ["", Draft.HOOK]:
			return 0.0
		return {"w": 4.0, "u": 3.5, "p": 3.0, "s": 2.0, "x": 1.0}[Draft.kind(id)] + rng.randf()
