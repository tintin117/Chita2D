class_name Modifiers extends RefCounted
## Every timed status on a hero (stun, slow, burn, shield, ...), Dota style: one store, one rule table.
## Each entry is {left, total, stacks}. DEFS says how a new application meets an old one:
##   stack "refresh"  keep the longer of the two timers (default)
##         "replace"  the new timer wins
##         "count"    add stacks up to `max`, timer refreshed (Burn, Stagger)
##   group   one member of a group at a time: any new one (even the same) is refused while one lasts (stun vs freeze)
##   blocks  groups (or single ids) this modifier refuses while it lasts (Blade Fury blocks every hold and the hex)
##   then    [id, secs] applied when this one runs out by itself (the stun immunity after a stun)
##   hide    never drawn (internal timers)
## Ticked on every peer: they are all started by casts that run everywhere (owner-only ones say so where they are set).

const HOLD := "hold"   ## stun / freeze / time stop: the hard disables, never more than one at a time
const HOLD_IMMUNITY := 1.0   ## after a hold wears off, no new one for this long: no stunlocks in a brawl

const DEFS := {
	# --- hard disables
	"stun": {"glyph": "stun", "color": Color(1.0, 0.86, 0.3), "debuff": true, "group": HOLD, "then": ["hold_immune", HOLD_IMMUNITY]},
	"frozen": {"glyph": "frost", "color": Color(0.55, 0.85, 1.0), "debuff": true, "group": HOLD, "then": ["hold_immune", HOLD_IMMUNITY]},
	"chrono": {"glyph": "hourglass", "color": Color(0.75, 0.6, 1.0), "debuff": true, "group": HOLD, "then": ["hold_immune", HOLD_IMMUNITY]},
	"hold_immune": {"hide": true, "blocks": [HOLD]},
	# --- other debuffs
	"hex": {"glyph": "egg", "color": Color(1.0, 0.92, 0.45), "debuff": true},
	"rooted": {"glyph": "chain", "color": Color(0.8, 0.75, 0.65), "debuff": true},
	"slow": {"glyph": "slow", "color": Color(0.45, 0.7, 1.0), "debuff": true},
	"weak": {"glyph": "weak", "color": Color(0.6, 0.8, 1.0), "debuff": true},
	"smoked": {"glyph": "cloud", "color": Color(0.7, 0.7, 0.78), "debuff": true},
	"revealed": {"glyph": "eye", "color": Color(1.0, 0.95, 0.5), "debuff": true},
	"burn": {"glyph": "flame", "color": Color(1.0, 0.5, 0.15), "debuff": true, "stack": "count", "max": 12},
	"stagger": {"glyph": "crack", "color": Color(1.0, 0.35, 0.25), "debuff": true, "stack": "count", "max": 3, "secs": 3.5},
	# --- buffs
	"angel": {"glyph": "halo", "color": Color(1.0, 0.88, 0.45), "stack": "replace"},
	"parry": {"glyph": "parry", "color": Color(0.7, 0.95, 1.0), "stack": "replace"},
	"spin": {"glyph": "spin", "color": Color(0.35, 1.0, 0.55), "stack": "replace", "blocks": [HOLD, "hex"]},
	"empowered": {"glyph": "up", "color": Color(1.0, 0.85, 0.3), "stack": "replace"},
	"veiled": {"glyph": "cloud", "color": Color(0.6, 0.55, 0.8)},
	"brace": {"glyph": "shield", "color": Color(0.45, 0.8, 1.0)},
	"fiend": {"glyph": "horns", "color": Color(1.0, 0.35, 0.3), "stack": "replace"},
	"overclock": {"glyph": "bolt", "color": Color(0.2, 1.0, 0.9), "stack": "replace"},
	"focus": {"glyph": "target", "color": Color(1.0, 0.85, 0.4), "stack": "replace"},
	"vanish": {"hide": true, "stack": "replace"},
	"lives_guard": {"hide": true},
	# --- pickup buffs (Player.buffs keeps their clocks; listed here for the art only)
	"damage": {"glyph": "sword", "color": Color(1.0, 0.45, 0.35)},
	"speed": {"glyph": "bolt", "color": Color(0.45, 1.0, 0.6)},
	"shield": {"glyph": "shield", "color": Color(0.92, 0.96, 1.0)},
	"warcry": {"glyph": "up", "color": Color(1.0, 0.5, 0.25)},
	"giant": {"glyph": "up", "color": Color(0.85, 0.6, 1.0)},
	"chicken": {"glyph": "egg", "color": Color(1.0, 0.92, 0.45)},
}

var _m := {}   ## id -> {"left": float, "total": float, "stacks": int}

static func def(id: String) -> Dictionary:
	return DEFS.get(id, {})

## Applies `id` for `secs` (`stacks` more for a counting modifier). Returns false when a rule refused it.
## `force` skips the group and block rules (Stillwake's time stop is an ult: it overrides any hold).
func add(id: String, secs: float, stacks := 1, force := false) -> bool:
	var d := def(id)
	if secs <= 0.0 and d.get("stack", "") != "count":
		return false
	var group: String = d.get("group", "")
	if not force and (blocked(id) or (group != "" and blocked(group))):
		return false
	if not force and group != "":
		for other in _m:   # the same one again too: a stun never extends a stun
			if def(other).get("group", "") == group:
				return false
	var e: Dictionary = _m.get(id, {})
	if e.is_empty():
		e = {"left": secs, "total": secs, "stacks": 0}
		_m[id] = e
	match d.get("stack", "refresh"):
		"replace":
			e.left = secs
			e.total = secs
		"count":
			e.left = secs if secs > 0.0 else d.get("secs", INF)
			e.total = e.left
			e.stacks = mini(e.stacks + stacks, d.get("max", 99))
			return true
		_:
			if secs >= e.left:
				e.left = secs
				e.total = secs
	e.stacks = 1
	return true

## True while something up blocks `group` (an immunity, Blade Fury).
func blocked(group: String) -> bool:
	for other in _m:
		if group in def(other).get("blocks", []):
			return true
	return false

func has(id: String) -> bool:
	return _m.has(id)

func left(id: String) -> float:
	return _m[id].left if _m.has(id) else 0.0

func stacks(id: String) -> int:
	return _m[id].stacks if _m.has(id) else 0

## Raw write for the old per-status timers (Player keeps `_stun_left` etc. as views of this store). 0 removes.
func set_left(id: String, secs: float) -> void:
	if secs <= 0.0:
		_m.erase(id)
	elif _m.has(id):
		_m[id].left = secs
		_m[id].total = maxf(_m[id].total, secs)
	else:
		_m[id] = {"left": secs, "total": secs, "stacks": 1}

## Raw write for a counter kept by its owner and replicated as an int (Burn, Stagger). A rise restarts the
## timer, so a puppet's badge still shows roughly how long the stacks have left.
func set_stacks(id: String, n: int) -> void:
	if n <= 0:
		_m.erase(id)
		return
	var was := stacks(id)
	if not _m.has(id):
		_m[id] = {"left": INF, "total": INF, "stacks": 0}
	_m[id].stacks = n
	if n > was:
		var secs: float = def(id).get("secs", INF)
		_m[id].left = secs
		_m[id].total = secs

func remove(id: String) -> void:
	_m.erase(id)

## Drops every member of `group` (a time stop clearing a stun) without starting their `then`.
func remove_group(group: String) -> void:
	for id in _m.keys():
		if def(id).get("group", "") == group:
			_m.erase(id)

func is_empty() -> bool:
	return _m.is_empty()

func clear() -> void:
	_m.clear()

func tick(delta: float) -> void:
	var ended := []
	for id in _m:
		_m[id].left -= delta
		if _m[id].left <= 0.0:
			ended.append(id)
	for id in ended:
		_m.erase(id)
	for id in ended:   # after the erase, so a `then` that is itself ending this tick starts fresh
		var then: Array = def(id).get("then", [])
		if not then.is_empty():
			add(then[0], then[1])

## What to draw, debuffs first: [{id, left, total, stacks}].
func shown() -> Array:
	var out := []
	for id in _m:
		if not def(id).get("hide", false):
			out.append({"id": id, "left": _m[id].left, "total": _m[id].total, "stacks": _m[id].stacks})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return def(a.id).get("debuff", false) and not def(b.id).get("debuff", false))
	return out
