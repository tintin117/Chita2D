class_name Draft extends RefCounted
## Draft Rounds: what can be bought, what it does, the gold, and the match rules (cycle, creeps, match HP, big rewards).
## Pure data, no nodes.
## Everyone starts as the same Bonker. A build is a Dictionary of item id -> level; ids are "kind:key":
##   w:<FsWeapon id>   a weapon                             (levels 1-3)
##   s:<skill id>      a hero skill                         (levels 1-3)
##   u:<FsLoot ult>    the F slot, charged by damage        (one at a time, levels 1-3)
##   p:<FsLoot passive>                                     (up to MAX_PASSIVES)
##   x:<stat>          stats and bag pieces                 (levels 1-5)
## Buying something you own raises its level (as in Brotato). Player.apply_build turns a build into a fighter.
## The backpack (docs/backpack_draft.md): every item takes cells in a grid of BAG_COLS columns, kept in the build under
## BAG as {"rows": int, "at": {id: Vector3i(x, y, rotation)}}. Above the grid sit two hand slots, LMB and RMB, each
## holding one weapon or skill whatever its shape (at = Vector3i(hand, -1, 0)); those are cast by hand. Weapons and skills
## in the grid fire by themselves at the nearest foe. A hand slot touches the grid cells right under it (HAND_COLS), so
## support items there buff it. Empty hands: Bonk and Hook.
## Tune everything in the constants.

const HOOK := "s:hook"                 ## in every starting bag, on RMB
const BAG := "bag"
const BAG_COLS := 5
const BAG_ROWS := 4                    ## to start with; more are bought (ROW_COSTS), so space competes with items for gold
const ROW_COSTS := [10, 14]            ## the 5th and 6th row
const HAND_COLS := [[0, 1], [3, 4]]    ## LMB, RMB: the grid columns of row 0 each hand slot touches
## Cells per kind at rotation 0: stat 1x1, passive 1x2, skill an L, weapon a 1x3 bar, ult 2x2.
const SHAPES := {"x": [Vector2i(0, 0)], "p": [Vector2i(0, 0), Vector2i(1, 0)],
	"s": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)], "w": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
	"u": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]}
## Star cells per kind, in the same frame as SHAPES (they turn with the item): a skill's notch and tip, a weapon's two ends.
## A weapon or skill whose star lands on another weapon or skill links the two, and each gets the other's gift (GIFTS).
## A star under a hand slot (row -1, see HAND_COLS) links to what that hand holds.
const STARS := {"s": [Vector2i(1, 0), Vector2i(2, 1)], "w": [Vector2i(-1, 0), Vector2i(3, 0)]}
## What each weapon and skill gives the items linked to it. Numbers fold into boosts(); the rest happens on cast (Player).
const GIFTS := {
	"s:hook": "refund", "s:rebound_shield": "shield", "s:ember_field": "burn", "s:fan_of_knives": "echo",
	"s:lightning_bolt": "cd", "s:keel_slam": "dmg", "s:wild_orb": "level", "s:shadow_rush": "haste",
	"s:arrow_rain": "volley", "s:rift_bolt": "heal",
	"w:slingshot": "cd", "w:firecracker": "burn", "w:hammer": "dmg", "w:frost_gun": "cd", "w:boomerang": "echo",
	"w:bomb_launcher": "dmg", "w:rocket": "dmg", "w:meteor": "level", "w:gatling": "volley",
}
const GIFT_TEXT := {
	"refund": "Each time it casts, linked items' cooldowns drop by 1.5 s",
	"shield": "Linked items' casts give you a 1 s shield",
	"burn": "Linked items' hits burn for 1.5 s after each of their casts",
	"echo": "Linked items cast a second copy at 40% damage",
	"cd": "Linked items: -20% cooldown",
	"dmg": "Linked items: +30% damage",
	"level": "Linked items: +1 level",
	"haste": "Linked items' casts give you a burst of speed",
	"volley": "Each time it casts, linked items fire too",
	"heal": "Linked items' casts heal you 3% of max HP",
}
const GIFT_DAMAGE := 0.3
const GIFT_COOLDOWN := 0.2
const AUTO_GAP := 0.8                  ## s; at most one bag item fires by itself this often, so your own hits stand out
const AUTO_CD := 2.5                   ## an auto-firing weapon or skill waits this much longer than one in a hand
const AUTO_RANGE := 380.0              ## px; a skill auto-fires at the nearest foe this close (weapons use their own reach)
## weapon -> [damage, cooldown] at level 1. The drop versions (FsWeapon.DEFS) are short-lived and far stronger; these
## last the whole match, so they sit near the Bonk's own 22 damage a second.
const WEAPONS := {"slingshot": [8, 0.4], "firecracker": [18, 1.2], "hammer": [26, 0.85], "frost_gun": [4, 0.28],
	"boomerang": [14, 1.1], "bomb_launcher": [24, 1.6], "rocket": [30, 1.7], "meteor": [16, 4.0], "gatling": [3, 0.15]}
const SKILLS := ["hook", "rebound_shield", "ember_field", "fan_of_knives", "lightning_bolt", "keel_slam", "wild_orb",
	"shadow_rush", "arrow_rain", "rift_bolt"]
const STATS := {
	"hp": {"name": "Tough Hide", "text": "+25 max HP", "mods": {"max_hp": 25}},
	"power": {"name": "Whetstone", "text": "Weapons and skills touching it deal +20% damage", "mods": {}, "near": {"damage": 0.2}},
	"swift": {"name": "Light Feet", "text": "+6% move speed", "mods": {"speed": 0.06}},
	"haste": {"name": "Battery", "text": "Weapons and skills touching it: -12% cooldown", "mods": {}, "near": {"cooldown": 0.12}},
	"banner": {"name": "War Banner", "text": "Weapons and skills in its row count as +1 level (up to Lv 5)", "mods": {}, "row": 1},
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
const LEVEL_DAMAGE := [1.0, 1.35, 1.75, 2.2, 2.7]      ## levels 4-5 only through War Banners
const LEVEL_COOLDOWN := [1.0, 0.9, 0.8, 0.72, 0.65]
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
const GRUNT_HP := 40.0                 ## Enemy "grunt" health before any multiplier (grunt_hits)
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

## The kind as a card says it: stats that buff their neighbours or their row are "Support".
static func kind_name(id: String) -> String:
	if kind(id) == "x" and (STATS[key(id)].has("near") or STATS[key(id)].has("row")):
		return "Support"
	return KIND_NAMES[kind(id)]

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
			return "%d damage every %.2f s." % w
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
	return build[id] if build.has(id) and id != BAG else 0

## The items of a build, without the bag layout.
static func items(build: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: String in build:
		if id != BAG:
			out.append(id)
	return out

static func owned_of_kind(build: Dictionary, k: String) -> String:
	for id in items(build):
		if kind(id) == k:
			return id
	return ""

static func passive_count(build: Dictionary) -> int:
	return items(build).filter(func(id: String) -> bool: return kind(id) == "p").size()

static func can_take(build: Dictionary, id: String) -> bool:
	if level_of(build, id) >= max_level(id):
		return false
	return kind(id) != "p" or passive_count(build) < MAX_PASSIVES

## The item buying `id` would throw away: only the ult is one at a time now (the bag limits the rest), or "".
static func replaces(build: Dictionary, id: String) -> String:
	if kind(id) != "u" or level_of(build, id) > 0:
		return ""
	return owned_of_kind(build, "u")

## Buys a level of `id`. A new item goes to the spot of the ult it replaces, else the first free spot (a free hand first
## for a weapon or skill); with no room the build comes back unchanged.
static func bought(build: Dictionary, id: String) -> Dictionary:
	var out := build.duplicate(true)
	var level := level_of(build, id)
	if level == 0:
		var old := replaces(build, id)
		var spot: Vector3i = at_of(build, old) if old != "" else free_spot(build, id)
		if spot.x < 0:
			return build
		out.erase(old)
		var bag := bag_of(out)
		bag.at.erase(old)
		bag.at[id] = spot
		out[BAG] = bag
	out[id] = level + 1
	return out

## The Hook in the RMB hand, an empty bag.
static func start_build() -> Dictionary:
	return {HOOK: 1, BAG: {"rows": BAG_ROWS, "at": {HOOK: hand_spot(1)}}}

## The spot of hand slot 0 (LMB) or 1 (RMB).
static func hand_spot(hand: int) -> Vector3i:
	return Vector3i(hand, -1, 0)

static func is_hand(at: Vector3i) -> bool:
	return at.y == -1 and at.x >= 0   # (-1, -1) is at_of's "not in the bag"

# --- the bag

## A build's bag, always well formed (a copy only when the build has none).
static func bag_of(build: Dictionary) -> Dictionary:
	var bag: Variant = build.get(BAG)
	if bag is Dictionary and bag.get("rows") is int and bag.get("at") is Dictionary:
		return bag
	return {"rows": BAG_ROWS, "at": {}}

static func rows_of(build: Dictionary) -> int:
	return int(bag_of(build).rows)

## Where `id` sits: Vector3i(x, y, rotation), x < 0 when it is not in the bag.
static func at_of(build: Dictionary, id: String) -> Vector3i:
	return bag_of(build).at.get(id, Vector3i(-1, -1, 0))

## The cells `id` covers placed at `at`: its kind's shape turned `at.z` quarter turns, top-left corner at (at.x, at.y).
static func cells(id: String, at: Vector3i) -> Array[Vector2i]:
	return _placed(id, at, SHAPES[kind(id)])

## The star cells of `id` placed at `at` (none in a hand, and none for passives, ults and stats).
static func stars(id: String, at: Vector3i) -> Array[Vector2i]:
	if is_hand(at) or not STARS.has(kind(id)):
		return [] as Array[Vector2i]
	return _placed(id, at, STARS[kind(id)])

## `pts` (in the SHAPES frame of `id`'s kind) turned and moved the way cells() places the shape.
static func _placed(id: String, at: Vector3i, pts: Array) -> Array[Vector2i]:
	var lo := Vector2i(99, 99)
	for shape_cell: Vector2i in SHAPES[kind(id)]:
		lo = lo.min(_turn(shape_cell, at.z))
	var out: Array[Vector2i] = []
	for p: Vector2i in pts:
		out.append(_turn(p, at.z) + Vector2i(at.x, at.y) - lo)
	return out

static func _turn(c: Vector2i, quarter_turns: int) -> Vector2i:
	for r in posmod(quarter_turns, 4):
		c = Vector2i(-c.y, c.x)
	return c

## Cell -> id of every item in the grid (not the hands).
static func grid(build: Dictionary) -> Dictionary:
	var out := {}
	var at: Dictionary = bag_of(build).at
	for id: String in at:
		if not is_hand(at[id]):
			for c in cells(id, at[id]):
				out[c] = id
	return out

## Could `id` sit at `at` (in bounds, overlapping nothing but itself)? A hand takes one weapon or skill.
static func fits(build: Dictionary, id: String, at: Vector3i) -> bool:
	if is_hand(at):
		var held := in_hand(build, at.x)
		return at.x in [0, 1] and at.z == 0 and kind(id) in ["w", "s"] and (held == "" or held == id)
	var taken := grid(build)
	var rows := rows_of(build)
	for c in cells(id, at):
		if c.x < 0 or c.y < 0 or c.x >= BAG_COLS or c.y >= rows or taken.get(c, id) != id:
			return false
	return true

## The first spot `id` fits, an empty hand first (a weapon LMB then RMB, a skill RMB then LMB); x < 0 when none.
static func free_spot(build: Dictionary, id: String) -> Vector3i:
	if kind(id) in ["w", "s"]:
		for hand: int in ([0, 1] if kind(id) == "w" else [1, 0]):
			if in_hand(build, hand) == "":
				return hand_spot(hand)
	var spots: Array[Vector3i] = []
	for y in rows_of(build):
		for x in BAG_COLS:
			for r in 4:
				spots.append(Vector3i(x, y, r))
	for spot in spots:
		if fits(build, id, spot):
			return spot
	return Vector3i(-1, -1, 0)

## Can buying `id` go anywhere: a level of something owned, the ult swap, or a free spot.
static func has_room(build: Dictionary, id: String) -> bool:
	return level_of(build, id) > 0 or replaces(build, id) != "" or free_spot(build, id).x >= 0

## The weapon or skill in hand slot 0 (LMB) or 1 (RMB), or "".
static func in_hand(build: Dictionary, hand: int) -> String:
	var at: Dictionary = bag_of(build).at
	for id: String in at:
		if at[id] == hand_spot(hand) and build.has(id):
			return id
	return ""

## The weapons and skills in the grid: they fire by themselves.
static func auto_items(build: Dictionary) -> Array[String]:
	return items(build).filter(func(id: String) -> bool:
		var at := at_of(build, id)
		return kind(id) in ["w", "s"] and at.y >= 0)

## The items touching `id` edge to edge; a hand slot touches the row-0 cells under it.
static func neighbours(build: Dictionary, id: String) -> Array[String]:
	var taken := grid(build)
	var out: Array[String] = []
	var at := at_of(build, id)
	if at.x < 0 and not is_hand(at):
		return out
	if is_hand(at):
		for x: int in HAND_COLS[at.x]:
			var n: String = taken.get(Vector2i(x, 0), "")
			if n != "" and n not in out:
				out.append(n)
		return out
	for c in cells(id, at):
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: String = taken.get(c + d, "")
			if n != "" and n != id and n not in out:
				out.append(n)
		for hand in 2:
			if c.y == 0 and c.x in HAND_COLS[hand]:
				var n := in_hand(build, hand)
				if n != "" and n not in out:
					out.append(n)
	return out

## The item a star cell lands on: a grid item, or what a hand holds for a star right under that hand; "" for none.
static func at_star(build: Dictionary, taken: Dictionary, star: Vector2i) -> String:
	if star.y == -1:
		for hand in 2:
			if star.x in HAND_COLS[hand]:
				return in_hand(build, hand)
		return ""
	return taken.get(star, "")

## The weapons and skills linked to weapon or skill `id`: its stars land on them, or theirs land on it.
static func linked(build: Dictionary, id: String) -> Array[String]:
	var out: Array[String] = []
	if kind(id) not in ["w", "s"]:
		return out
	var taken := grid(build)
	for star in stars(id, at_of(build, id)):
		var n := at_star(build, taken, star)
		if n != "" and n != id and kind(n) in ["w", "s"] and n not in out:
			out.append(n)
	for other in items(build):
		if other == id or other in out or kind(other) not in ["w", "s"]:
			continue
		for star in stars(other, at_of(build, other)):
			if at_star(build, taken, star) == id:
				out.append(other)
				break
	return out

## The gifts `id` gets from what it is linked to, one per link: ["burn", "echo", ...].
static func gifts_to(build: Dictionary, id: String) -> Array[String]:
	var out: Array[String] = []
	for other in linked(build, id):
		if GIFTS.has(other):
			out.append(GIFTS[other])
	return out

## What the bag does to weapon or skill `id`: [level with War Banners and gifts (up to 5), damage mult, cooldown mult].
static func boosts(build: Dictionary, id: String) -> Array:
	var level := level_of(build, id)
	var at := at_of(build, id)
	if at.x < 0 and not is_hand(at):
		return [maxi(level, 1), 1.0, 1.0]
	var rows := {}
	if not is_hand(at):   # the hands are in no row
		for c in cells(id, at):
			rows[c.y] = true
	var dmg := 1.0
	var cd := 1.0
	for other in items(build):
		if kind(other) != "x" or other == id:
			continue
		var stat: Dictionary = STATS[key(other)]
		var other_at := at_of(build, other)
		if stat.has("row") and not is_hand(other_at) and other_at.x >= 0 \
				and cells(other, other_at).any(func(c: Vector2i) -> bool: return rows.has(c.y)):
			level += int(stat.row) * level_of(build, other)
		if stat.has("near") and other in neighbours(build, id):
			dmg += stat.near.get("damage", 0.0) * level_of(build, other)
			cd -= stat.near.get("cooldown", 0.0) * level_of(build, other)
	for gift in gifts_to(build, id):
		match gift:
			"dmg": dmg += GIFT_DAMAGE
			"cd": cd -= GIFT_COOLDOWN
			"level": level += 1
	level = clampi(level, 1, LEVEL_DAMAGE.size())
	return [level, LEVEL_DAMAGE[level - 1] * dmg, LEVEL_COOLDOWN[level - 1] * maxf(cd, 0.4)]

## A weapon or skill of the build as its own spell, levels and bag boosts on, `dmg_mult` (the fighter's own) on top.
static func item_spell(build: Dictionary, id: String, dmg_mult := 1.0) -> Spell:
	var b := boosts(build, id)
	if kind(id) == "w":
		var base: Array = WEAPONS[key(id)]
		return FsWeapon.make_permanent(key(id), roundi(base[0] * b[1] * dmg_mult), base[1] * b[2])
	var spell := Hero.make_skill(key(id))
	var skill_owner := Hero.owner_of(key(id))
	if skill_owner and skill_owner.rmb_cd > 0.0:
		spell.cooldown = skill_owner.rmb_cd
	spell.damage = roundi(spell.damage * b[1] * dmg_mult)
	spell.cooldown *= b[2]
	return spell

## A build from another peer, cut down to what a shop could have sold and a bag that holds together. Items with no
## valid spot are dropped.
static func sanitize(build: Dictionary) -> Dictionary:
	var ids := all_ids()
	var given := bag_of(build)
	var rows := clampi(given.rows, BAG_ROWS, BAG_ROWS + ROW_COSTS.size())
	var out := {BAG: {"rows": rows, "at": {}}}
	for id: Variant in build:
		if not (id is String and id in ids and build[id] is int):
			continue
		if kind(id) == "u" and owned_of_kind(out, "u") != "":
			continue
		if kind(id) == "p" and passive_count(out) >= MAX_PASSIVES:
			continue
		var at: Variant = given.at.get(id)
		if not (at is Vector3i and fits(out, id, at)):
			continue
		out[id] = clampi(build[id], 1, max_level(id))
		out[BAG].at[id] = at
	return out

## Every stat the build adds, summed (Player._gear).
static func mods(build: Dictionary) -> Dictionary:
	var out := {}
	for id in items(build):
		if kind(id) != "x":
			continue
		var m: Dictionary = STATS[key(id)].mods
		for stat: String in m:
			out[stat] = out.get(stat, 0.0) + m[stat] * int(build[id])
	return out

## The fighter a build describes: the Bonker with what its hands hold, its ult and passives written onto a fresh copy.
## A skill in the LMB hand replaces the Bonk; a weapon in a hand is put on by Player.apply_build.
static func hero_for(build: Dictionary) -> Hero:
	var h := Hero.bonker().duplicate() as Hero
	var names: PackedStringArray = []
	var texts: PackedStringArray = []
	var lmb := in_hand(build, 0)
	if kind(lmb) == "s":
		h.basic_name = title(lmb)   # kit_for puts the skill itself in the slot
	var rmb := in_hand(build, 1)
	if kind(rmb) == "s":
		var skill_owner := Hero.owner_of(key(rmb))
		h.rmb_skill = key(rmb)
		h.rmb_cd = skill_owner.rmb_cd
		h.rmb_text = skill_owner.rmb_text
	for id in items(build):
		match kind(id):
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

## The kit of hero_for(build): a skill in a hand is the bag's own version of it (levels and boosts on).
static func kit_for(h: Hero, build: Dictionary) -> Array[Spell]:
	var kit := h.make_kit()
	for hand in 2:
		var id := in_hand(build, hand)
		if kind(id) == "s":
			kit[hand] = item_spell(build, id)
	var ult := owned_of_kind(build, "u")
	if ult != "" and kit.size() > 2 and build[ult] > 1:
		kit[2].damage = roundi(kit[2].damage * LEVEL_DAMAGE[build[ult] - 1])
		kit[2].cooldown *= LEVEL_COOLDOWN[build[ult] - 1]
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

## How many hits of weapon or skill `id` a round-one grunt takes at `level` and at the next one, for the shop card:
## "Grunt: 5 hits" for a new item, "Grunt: 5 > 4 hits" for an owned one, "" for items that deal no damage of their own.
static func grunt_hits(id: String, level: int) -> String:
	var base := 0.0
	if kind(id) == "w":
		base = float(WEAPONS[key(id)][0])
	elif kind(id) == "s":
		base = float(Hero.make_skill(key(id)).damage)
	if base <= 0.0:
		return ""
	var hp := GRUNT_HP * CREEP_HP_BASE
	var hits := func(lv: int) -> int: return ceili(hp / (base * LEVEL_DAMAGE[clampi(lv, 1, LEVEL_DAMAGE.size()) - 1]))
	if level <= 0 or level >= max_level(id):
		return "Grunt: %d hits" % hits.call(maxi(level, 1))
	return "Grunt: %d > %d hits" % [hits.call(level), hits.call(level + 1)]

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
	var build := Draft.start_build()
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
	func _random_id(kinds: Array, skip: Array, need_room := false) -> String:
		var pool: Array[String] = []
		var weights: Array[float] = []
		var total := 0.0
		for id in Draft.all_ids():
			if Draft.kind(id) in kinds and Draft.can_take(build, id) and id not in skip and (not need_room or Draft.has_room(build, id)):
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
			var id := _random_id(group[0], [], true)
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
		return i >= 0 and i < offers.size() and offers[i] != "" and gold >= Draft.cost(offers[i]) and Draft.can_take(build, offers[i]) \
			and Draft.has_room(build, offers[i])

	## The price of the next bag row, -1 when the bag is as big as it gets.
	func row_cost() -> int:
		var n := Draft.rows_of(build) - Draft.BAG_ROWS
		return Draft.ROW_COSTS[n] if n < Draft.ROW_COSTS.size() else -1

	func buy_row() -> bool:
		var c := row_cost()
		if c < 0 or gold < c:
			return false
		gold -= c
		build = build.duplicate(true)
		build[Draft.BAG] = Draft.bag_of(build)
		build[Draft.BAG].rows += 1
		return true

	## Puts an owned item at `at` (x, y, rotation) if it fits there.
	func move(id: String, at: Vector3i) -> bool:
		if not build.has(id) or id == Draft.BAG or not Draft.fits(build, id, at):
			return false
		build = build.duplicate(true)
		build[Draft.BAG] = Draft.bag_of(build)
		build[Draft.BAG].at[id] = at
		return true

	## Trades the places of two owned items (dropping one on a full hand); false when either would not fit.
	func swap(a: String, b: String) -> bool:
		if not (build.has(a) and build.has(b)) or a == b or Draft.BAG in [a, b]:
			return false
		var spot_a := Draft.at_of(build, a)
		var spot_b := Draft.at_of(build, b)
		var t := build.duplicate(true)
		t[Draft.BAG] = Draft.bag_of(t)
		t[Draft.BAG].at.erase(a)
		t[Draft.BAG].at.erase(b)
		if not Draft.fits(t, a, spot_b):
			return false
		t[Draft.BAG].at[a] = spot_b
		if not Draft.fits(t, b, spot_a):
			return false
		t[Draft.BAG].at[b] = spot_a
		build = t
		return true

	## What selling `id` pays back: half of everything spent on it.
	func refund(id: String) -> int:
		return Draft.cost(id) * Draft.level_of(build, id) / 2

	func sell(id: String) -> bool:
		if not build.has(id) or id == Draft.BAG:
			return false
		gold += refund(id)
		build = build.duplicate(true)
		build.erase(id)
		build[Draft.BAG] = Draft.bag_of(build)
		build[Draft.BAG].at.erase(id)
		return true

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
			if row_cost() > 0 and gold >= row_cost() + 6 and buy_row():
				continue
			if gold < Draft.REROLL_COST + 12 or not reroll():
				return

	func _bot_score(id: String) -> float:
		if build.has(id):
			return 5.0
		if Draft.replaces(build, id) != "":
			return 0.0
		return {"w": 4.0, "u": 3.5, "p": 3.0, "s": 2.0, "x": 1.0}[Draft.kind(id)] + rng.randf()
