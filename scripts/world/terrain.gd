class_name Terrain extends RefCounted
## Terrain that changes how a fight goes (placed as TerrainFeature nodes under a level's Features node):
##   reeds    hide you: foes farther than REEDS_SEEN cannot see or lock onto you; attacking or being hit shows you
##   sand     quicksand: SAND_SLOW movement while you stand in it
##   spring   heals SPRING_HEAL HP a second while you stand in it (always somewhere exposed)
##   fire     adds a Burn stack every FIRE_TICK seconds while you stand in it
##   geyser   every GEYSER_PERIOD s: rumbles for GEYSER_WARN s, then launches everyone over it outward. A launch, so an
##            Off-Balance hero can go in the water off it (Player.knock_guard)
## The live map's features are registered here (WorldMap); every peer computes the same thing from positions, and the
## effects run on each player's own peer like every other effect on them.

const KINDS := ["reeds", "sand", "spring", "fire", "geyser"]
const REEDS_SEEN := 180.0
const REVEAL := 1.0          ## seconds an attack or a hit shows a hidden hero
const SAND_SLOW := 0.55
const SPRING_HEAL := 8       ## per second
const FIRE_TICK := 0.5
const GEYSER_PERIOD := 8.0
const GEYSER_WARN := 1.2
const GEYSER_KNOCK := 1150.0

static var features: Array[Dictionary] = []   ## {kind, pos, r, phase}; the playing map's
static var clock := 0.0                       ## seconds since the playing map was built (geyser timing)

static func clear() -> void:
	features.clear()
	clock = 0.0

static func add(kind: String, pos: Vector2, r: float, phase := 0.0) -> void:
	features.append({"kind": kind, "pos": pos, "r": r, "phase": phase})

## The feature of `kind` under `pos` (feet), or an empty Dictionary. Ellipse test: the features lie on the 2:1 floor.
static func at(pos: Vector2, kind: String) -> Dictionary:
	for f: Dictionary in features:
		if f.kind == kind and inside(f, pos):
			return f
	return {}

static func inside(f: Dictionary, pos: Vector2) -> bool:
	var d: Vector2 = pos - f.pos
	return Vector2(d.x, d.y * 2.0).length() <= f.r

## How many eruptions geyser `f` has had by `t`: a player is launched when this goes up while it stands on it.
static func eruptions(f: Dictionary, t := clock) -> int:
	return floori((t + f.phase) / GEYSER_PERIOD)

## 0 while a geyser sleeps, then 0..1 over its warning: how close it is to blowing.
static func warning(f: Dictionary, t := clock) -> float:
	var into := fposmod(t + f.phase, GEYSER_PERIOD)
	return clampf((into - (GEYSER_PERIOD - GEYSER_WARN)) / GEYSER_WARN, 0.0, 1.0)

## Seconds since geyser `f` last blew (for the burst on screen).
static func since_eruption(f: Dictionary, t := clock) -> float:
	return fposmod(t + f.phase, GEYSER_PERIOD)
