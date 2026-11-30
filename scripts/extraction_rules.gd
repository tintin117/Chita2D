class_name ExtractionRules extends RefCounted
## The Extraction mode's run, as plain data and the rules that change it. A day is two levels: the camp by daylight
## (ExtractionDay: farm, cook, build, craft, train) and the wilds by night (Extraction: gather and get home). The run is
## one Dictionary that travels in Net.settings.camp from level to level:
##   day, phase ("day" | "night"), mouths, stock {kind: n}, levels {building: n}, plots [{crop, age, watered}],
##   pantry {recipe: n}, members {peer: {gear: {slot: tier}, ranks: [basic, skill], focus, meal}},
##   hungry (nights in a row somebody went without food), over, report
## Day work is a list ["verb", arguments...] checked by refusal() and carried out by apply().
## ponytail: the run lives as long as the session; write the dictionary to user:// when a run should survive a restart.

const KINDS := ["wood", "stone", "iron", "veg", "meat", "herb", "seed", "essence"]
const NAMES := {"wood": "Wood", "stone": "Stone", "iron": "Iron", "veg": "Vegetables", "meat": "Meat", "herb": "Herbs",
	"seed": "Seeds", "essence": "Essence"}
const COLORS := {"wood": Color(0.85, 0.62, 0.35), "stone": Color(0.72, 0.78, 0.86), "iron": Color(0.98, 0.6, 0.4),
	"veg": Color(1.0, 0.72, 0.25), "meat": Color(1.0, 0.42, 0.45), "herb": Color(0.8, 0.5, 1.0), "seed": Color(0.62, 0.9, 0.45),
	"essence": Color(0.4, 0.95, 1.0)}

# --- tuning (first guesses, none playtested)
const DAY_SECONDS := 210.0    ## daylight at the camp
const STARVE_NIGHTS := 2      ## somebody hungry this many nights running ends the run
const RAW_MEAL := 3           ## raw vegetables / meat one eats when there is no cooked meal
const HUNGRY_HP := 0.25       ## share of max health a hungry fighter loses for the night
const CARRY := 16             ## pack size: roomy enough that going home is a choice, not just a full pack
const PACK_BONUS := 6         ## per Storehouse level
const HOUSE_HP := 25          ## per House level
const WARD_SLOW := 0.15       ## per Ward Stones level, off the passive threat
const TOWER_SPEED := 0.2      ## per Watchtower level, faster gate
const FOCUS_CHARGE := 0.34    ## per focus level, share of the ult ready at nightfall
const MAX_LEVEL := 3
const MAX_PLOTS := 16
const BUILDINGS := {   ## cost: per mouth, times the level being built
	"farm": {"name": "Farm", "text": "Two more crop plots per level.", "cost": {"wood": 3, "stone": 1}},
	"kitchen": {"name": "Kitchen", "text": "Cook meals. Higher levels know richer recipes.", "cost": {"wood": 2, "stone": 2}},
	"store": {"name": "Storehouse", "text": "Everyone's night pack holds 6 more per level.", "cost": {"wood": 3, "stone": 1}},
	"house": {"name": "House", "text": "A warm bed: +25 max health per level.", "cost": {"wood": 2, "stone": 2}},
	"forge": {"name": "Forge", "text": "Craft weapons, armor and trinkets. The level caps the quality.", "cost": {"stone": 2, "iron": 1}},
	"shrine": {"name": "Shrine", "text": "Train skills. The level caps the rank.", "cost": {"stone": 2, "essence": 1}},
	"ward": {"name": "Ward Stones", "text": "The Demon wakes 15% slower per level.", "cost": {"stone": 3, "essence": 1}},
	"tower": {"name": "Watchtower", "text": "The way home opens 20% faster per level.", "cost": {"wood": 3, "iron": 1}},
}
const CROPS := {   ## one seed to plant; grows a night for every day it was watered; the harvest gives the seed back
	"carrot": {"name": "Carrots", "nights": 1, "kind": "veg", "amount": 2},
	"pumpkin": {"name": "Pumpkins", "nights": 2, "kind": "veg", "amount": 6},
	"moonherb": {"name": "Moonherbs", "nights": 2, "kind": "herb", "amount": 3},
}
## Plainest first: that is the order they are eaten in when nobody chooses.
const RECIPES := {
	"stew": {"name": "Vegetable Stew", "kitchen": 1, "cost": {"veg": 3}, "mods": {}, "text": "Fills a belly."},
	"roast": {"name": "Roast Meat", "kitchen": 1, "cost": {"meat": 2}, "mods": {"damage": 0.15}, "text": "+15% damage"},
	"broth": {"name": "Moonherb Broth", "kitchen": 2, "cost": {"herb": 2, "veg": 1}, "mods": {"speed": 0.1, "cooldown": 0.12},
		"text": "+10% speed, 12% shorter cooldowns"},
	"pie": {"name": "Hunter's Pie", "kitchen": 2, "cost": {"meat": 1, "veg": 3}, "mods": {"max_hp": 50}, "text": "+50 max health"},
	"feast": {"name": "Camp Feast", "kitchen": 3, "cost": {"meat": 2, "veg": 3, "herb": 2},
		"mods": {"damage": 0.15, "max_hp": 50, "speed": 0.08, "cooldown": 0.1}, "text": "A bit of everything good"},
}
const GEAR_COST := {   ## per tier
	"weapon": {"iron": 2, "wood": 2},
	"armor": {"iron": 2, "stone": 2},
	"trinket": {"essence": 2, "stone": 1},
}
const SKILL_BASIC := 0
const SKILL_RMB := 1
const SKILL_FOCUS := 2

## What each verb takes after it; refusal() rejects anything else, since actions arrive from other peers.
const SIGNATURES := {"build": [TYPE_STRING], "plant": [TYPE_INT, TYPE_STRING], "water": [TYPE_INT], "harvest": [TYPE_INT],
	"cook": [TYPE_STRING], "eat": [TYPE_INT, TYPE_STRING], "forge": [TYPE_INT, TYPE_STRING], "train": [TYPE_INT, TYPE_INT]}

static func fresh(mouths: int) -> Dictionary:
	var stock := {}
	for kind: String in KINDS:
		stock[kind] = 0
	stock.wood = 3 * mouths
	stock.stone = mouths
	var camp := {"day": 1, "phase": "day", "mouths": mouths, "stock": stock, "levels": {"kitchen": 1}, "plots": [],
		"pantry": {"stew": mouths}, "members": {}, "hungry": 0, "over": false, "report": {}}
	_fit_plots(camp)
	stock.seed = camp.plots.size() + 2
	return camp

# --- queries ------------------------------------------------------------------------------------------------------

static func level(camp: Dictionary, id: String) -> int:
	return camp.get("levels", {}).get(id, 0)

static func capacity(camp: Dictionary) -> int:
	return CARRY + PACK_BONUS * level(camp, "store")

static func total(values: Dictionary) -> int:
	return values.values().reduce(func(sum: int, n: int) -> int: return sum + n, 0)

static func plot_count(camp: Dictionary) -> int:
	return mini(camp.mouths + 2 + 2 * level(camp, "farm"), MAX_PLOTS)

## The record of one player, made the first time it is asked for.
static func member(camp: Dictionary, id: int) -> Dictionary:
	return camp.members.get_or_add(id, {"gear": {"weapon": 0, "armor": 0, "trinket": 0}, "ranks": [1, 1], "focus": 0, "meal": ""})

static func ripe(plot: Dictionary) -> bool:
	return plot.crop != "" and plot.age >= CROPS[plot.crop].nights

## "3 wood, 1 iron" for a cost or a haul.
static func amounts(values: Dictionary) -> String:
	var parts: PackedStringArray = []
	for kind: String in KINDS:
		if values.get(kind, 0) > 0:
			parts.append("%d %s" % [values[kind], NAMES[kind].to_lower()])
	return ", ".join(parts) if not parts.is_empty() else "nothing"

static func can_pay(camp: Dictionary, price: Dictionary) -> bool:
	return price.keys().all(func(kind: String) -> bool: return camp.stock[kind] >= price[kind])

static func build_cost(camp: Dictionary, id: String) -> Dictionary:
	return _times(BUILDINGS[id].cost, (level(camp, id) + 1) * camp.mouths)

static func gear_cost(slot: String, tier: int) -> Dictionary:
	return _times(GEAR_COST[slot], tier)

static func gear_item(slot: String, tier: int) -> Item:
	for it in Item.all():
		if it.slot == slot and it.rarity == tier - 1:
			return it
	return null

## A skill's level: ranks start at 1, focus at 0.
static func skill_level(camp: Dictionary, who: int, skill: int) -> int:
	var m := member(camp, who)
	return m.focus if skill == SKILL_FOCUS else m.ranks[skill]

static func skill_cap(camp: Dictionary, skill: int) -> int:
	return level(camp, "shrine") + (0 if skill == SKILL_FOCUS else 1)

static func train_cost(camp: Dictionary, who: int, skill: int) -> Dictionary:
	var now := skill_level(camp, who, skill)
	return {"essence": 2 * (now + 1)} if skill == SKILL_FOCUS else {"essence": 2 * now, "herb": now}

## Meals the camp can still serve: cooked ones, then what the raw food stretches to.
static func servings(camp: Dictionary) -> int:
	return total(camp.pantry) + (camp.stock.veg + camp.stock.meat) / RAW_MEAL

static func unfed(camp: Dictionary, ids: Array) -> Array:
	return ids.filter(func(id: int) -> bool: return member(camp, id).meal == "")

## The simplest cooked meal in the pantry, or "".
static func plainest_meal(camp: Dictionary) -> String:
	for recipe: String in RECIPES:
		if camp.pantry.get(recipe, 0) > 0:
			return recipe
	return ""

## Everything the camp gives a fighter besides gear and ranks: the house, today's meal, and hunger in the night.
static func bonus_mods(camp: Dictionary, who: int, hero_hp: int) -> Dictionary:
	var out := {"max_hp": HOUSE_HP * level(camp, "house")}
	var meal: String = member(camp, who).meal
	if RECIPES.has(meal):
		for stat: String in RECIPES[meal].mods:
			out[stat] = out.get(stat, 0) + RECIPES[meal].mods[stat]
	if camp.phase == "night" and who in camp.report.get("hungry", []):
		out.max_hp -= int(hero_hp * HUNGRY_HP)
	return out

# --- day work -----------------------------------------------------------------------------------------------------

## Why `action` cannot be done, or "" if it can.
static func refusal(camp: Dictionary, action: Array) -> String:
	if camp.over or camp.phase != "day":
		return "Not now"
	if action.is_empty() or not action[0] is String or not SIGNATURES.has(action[0]):
		return "Unknown"
	var takes: Array = SIGNATURES[action[0]]
	if action.size() != takes.size() + 1 or range(takes.size()).any(func(i: int) -> bool: return typeof(action[i + 1]) != takes[i]):
		return "Unknown"
	match action[0]:
		"build":
			if not BUILDINGS.has(action[1]):
				return "Unknown"
			if level(camp, action[1]) >= MAX_LEVEL:
				return "Fully built"
			return _short(camp, build_cost(camp, action[1]))
		"plant", "water", "harvest":
			if action[1] < 0 or action[1] >= camp.plots.size():
				return "Unknown"
			var plot: Dictionary = camp.plots[action[1]]
			if action[0] == "plant":
				if not CROPS.has(action[2]):
					return "Unknown"
				if plot.crop != "":
					return "Already planted"
				return _short(camp, {"seed": 1})
			if plot.crop == "":
				return "Nothing planted"
			if action[0] == "harvest":
				return "" if ripe(plot) else "Not ripe yet"
			return "Already watered" if plot.watered else ("Ripe: harvest it" if ripe(plot) else "")
		"cook":
			if not RECIPES.has(action[1]):
				return "Unknown"
			if level(camp, "kitchen") < RECIPES[action[1]].kitchen:
				return "Needs Kitchen %d" % RECIPES[action[1]].kitchen
			return _short(camp, RECIPES[action[1]].cost)
		"eat":
			if not RECIPES.has(action[2]):
				return "Unknown"
			if member(camp, action[1]).meal != "":
				return "Already ate today"
			return "" if camp.pantry.get(action[2], 0) > 0 else "None cooked"
		"forge":
			if not GEAR_COST.has(action[2]):
				return "Unknown"
			var tier: int = member(camp, action[1]).gear[action[2]] + 1
			if tier > MAX_LEVEL:
				return "Best there is"
			if level(camp, "forge") < tier:
				return "Needs Forge %d" % tier
			return _short(camp, gear_cost(action[2], tier))
		"train":
			if action[2] < SKILL_BASIC or action[2] > SKILL_FOCUS:
				return "Unknown"
			var now := skill_level(camp, action[1], action[2])
			if now >= (MAX_LEVEL if action[2] == SKILL_FOCUS else MAX_LEVEL + 1):
				return "Mastered"
			if now >= skill_cap(camp, action[2]):
				return "Needs Shrine %d" % (level(camp, "shrine") + 1)
			return _short(camp, train_cost(camp, action[1], action[2]))
	return "Unknown"

## Carries `action` out on `camp`. False (and no change) if refusal() says why not.
static func apply(camp: Dictionary, action: Array) -> bool:
	if refusal(camp, action) != "":
		return false
	match action[0]:
		"build":
			_pay(camp, build_cost(camp, action[1]))
			camp.levels[action[1]] = level(camp, action[1]) + 1
			_fit_plots(camp)
		"plant":
			_pay(camp, {"seed": 1})
			camp.plots[action[1]] = {"crop": action[2], "age": 0, "watered": false}
		"water":
			camp.plots[action[1]].watered = true
		"harvest":
			var crop: Dictionary = CROPS[camp.plots[action[1]].crop]
			camp.stock[crop.kind] += crop.amount
			camp.stock.seed += 1
			camp.plots[action[1]] = {"crop": "", "age": 0, "watered": false}
		"cook":
			_pay(camp, RECIPES[action[1]].cost)
			camp.pantry[action[1]] = camp.pantry.get(action[1], 0) + 1
		"eat":
			camp.pantry[action[2]] -= 1
			member(camp, action[1]).meal = action[2]
		"forge":
			var m := member(camp, action[1])
			_pay(camp, gear_cost(action[2], m.gear[action[2]] + 1))
			m.gear[action[2]] += 1
		"train":
			_pay(camp, train_cost(camp, action[1], action[2]))
			var m := member(camp, action[1])
			if action[2] == SKILL_FOCUS:
				m.focus += 1
			else:
				m.ranks[action[2]] += 1
	return true

# --- the turn of the day ------------------------------------------------------------------------------------------

## Leaving for the night: everyone who has not eaten gets the plainest meal, else raw food, else goes hungry.
## Returns the new camp; report.hungry lists who went without.
static func dusk(camp: Dictionary, ids: Array) -> Dictionary:
	var next := camp.duplicate(true)
	next.mouths = maxi(ids.size(), 1)
	var order := ids.duplicate()
	order.sort()
	var hungry: Array = []
	for id: int in order:
		var m := member(next, id)
		if m.meal != "":
			continue
		var meal := plainest_meal(next)
		if meal != "":
			next.pantry[meal] -= 1
			m.meal = meal
		elif next.stock.veg + next.stock.meat >= RAW_MEAL:
			var veg := mini(next.stock.veg, RAW_MEAL)
			next.stock.veg -= veg
			next.stock.meat -= RAW_MEAL - veg
			m.meal = "raw"
		else:
			hungry.append(id)
	next.hungry = camp.hungry + 1 if not hungry.is_empty() else 0
	next.phase = "night"
	next.report = {"hungry": hungry}
	return next

## Back at the camp: the haul goes into stock, watered crops grow, yesterday's meals wear off. Returns the new camp.
static func dawn(camp: Dictionary, haul: Dictionary) -> Dictionary:
	var next := camp.duplicate(true)
	for kind: String in KINDS:
		next.stock[kind] += haul.get(kind, 0)
	var grew := 0
	var dry := 0
	var ready := 0
	for plot: Dictionary in next.plots:
		if plot.crop != "" and not ripe(plot):
			if plot.watered:
				plot.age += 1
				grew += 1
			else:
				dry += 1
		if ripe(plot):
			ready += 1
		plot.watered = false
	next.over = next.hungry >= STARVE_NIGHTS
	next.report = {"day": camp.day, "haul": haul.duplicate(), "grew": grew, "dry": dry, "ripe": ready,
		"hungry": camp.report.get("hungry", [])}
	next.phase = "day"
	if not next.over:
		next.day += 1
		for m: Dictionary in next.members.values():
			m.meal = ""
	_fit_plots(next)
	return next

# --- helpers ------------------------------------------------------------------------------------------------------

## Plots are only ever added: a smaller crew keeps its field.
static func _fit_plots(camp: Dictionary) -> void:
	while camp.plots.size() < plot_count(camp):
		camp.plots.append({"crop": "", "age": 0, "watered": false})

static func _times(price: Dictionary, k: int) -> Dictionary:
	var out := {}
	for kind: String in price:
		out[kind] = price[kind] * k
	return out

static func _short(camp: Dictionary, price: Dictionary) -> String:
	for kind: String in price:
		if camp.stock[kind] < price[kind]:
			return "Need %d more %s" % [price[kind] - camp.stock[kind], NAMES[kind].to_lower()]
	return ""

static func _pay(camp: Dictionary, price: Dictionary) -> void:
	for kind: String in price:
		camp.stock[kind] -= price[kind]
