class_name Terrain extends RefCounted
## Terrain that changes how a fight goes (placed as TerrainFeature nodes under a level's Features node):
##   reeds    hide you: foes farther than REEDS_SEEN cannot see or lock onto you; attacking or being hit shows you
##   sand     quicksand: SAND_SLOW movement while you stand in it
##   spring   heals SPRING_HEAL HP a second while you stand in it (always somewhere exposed)
##   fire     adds a Burn stack every FIRE_TICK seconds while you stand in it
##   geyser   every GEYSER_PERIOD s: rumbles for GEYSER_WARN s, then launches everyone over it outward. A launch, so an
##            Off-Balance hero can go in the water off it (Player.knock_guard)
##   sweeper  a log arm `r` long turning round its post at SWEEP_SPEED: touching it knocks you along its swing (no damage;
##            a launch, so it can take an Off-Balance hero into the water)
##   sinking  ground that sinks every SINK_PERIOD s: shakes for SINK_WARN s, then is deep water for SINK_DOWN s (whoever
##            stands on it drowns), then rises again
## The live map's features are registered here (WorldMap); every peer computes the same thing from positions, and the
## effects run on each player's own peer like every other effect on them.

const KINDS := ["reeds", "sand", "spring", "fire", "geyser", "sweeper", "sinking"]
const REEDS_SEEN := 180.0
const REVEAL := 1.0          ## seconds an attack or a hit shows a hidden hero
const SAND_SLOW := 0.55
const SPRING_HEAL := 8       ## per second
const FIRE_TICK := 0.5
const GEYSER_PERIOD := 8.0
const GEYSER_WARN := 1.2
const GEYSER_KNOCK := 1150.0
const SWEEP_SPEED := 1.3     ## radians a second (one turn in about 4.8 s)
const SWEEP_HALF := 30.0     ## how thick the arm is, each side (floor px)
const SWEEP_KNOCK := 950.0
const SWEEP_AGAIN := 0.6     ## seconds before a sweeper arm (any) can hit you again
const SINK_PERIOD := 7.0
const SINK_WARN := 1.3
const SINK_DOWN := 2.4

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

## Sweeper `f`'s arm angle on the floor at `t` (radians; phase is seconds ahead).
static func sweep_angle(f: Dictionary, t := clock) -> float:
	return fposmod((t + f.phase) * SWEEP_SPEED, TAU)

## Sweeper `f`'s arm tip at `t` (world px): the arm runs from the post along the 2:1 floor.
static func sweep_tip(f: Dictionary, t := clock) -> Vector2:
	var a := sweep_angle(f, t)
	return f.pos + Vector2(cos(a), sin(a) * 0.5) * f.r

## The knock sweeper `f` gives feet at `pos` at `t`: along the swing (screen px/s), or ZERO when the arm is not there.
static func sweep_knock(f: Dictionary, pos: Vector2, t := clock) -> Vector2:
	var d: Vector2 = pos - f.pos
	var flat := Vector2(d.x, d.y * 2.0)   # on the floor the arm is a plain spoke of a circle
	if flat.length() > f.r + SWEEP_HALF or flat.length() < 8.0:
		return Vector2.ZERO
	var a := sweep_angle(f, t)
	var arm := Vector2.from_angle(a)
	var along := flat.dot(arm)
	if along < 0.0 or absf(flat.cross(arm)) > SWEEP_HALF:
		return Vector2.ZERO
	var swing := Vector2(-arm.y, arm.x)   # the way the arm turns (angle grows)
	return Vector2(swing.x, swing.y * 0.5).normalized() * SWEEP_KNOCK

## 0 solid, then 0..1 over the shaking, then 1 while sinking ground `f` is under water.
static func sink_level(f: Dictionary, t := clock) -> float:
	var into := fposmod(t + f.phase, SINK_PERIOD)
	var warn_at := SINK_PERIOD - SINK_DOWN - SINK_WARN
	if into < warn_at:
		return 0.0
	return minf((into - warn_at) / SINK_WARN, 1.0)

## True while sinking ground `f` is water.
static func sunk(f: Dictionary, t := clock) -> bool:
	return sink_level(f, t) >= 1.0

## True if `pos` is on sinking ground that is under water now.
static func sunk_at(pos: Vector2) -> bool:
	for f: Dictionary in features:
		if f.kind == "sinking" and sunk(f) and inside(f, pos):
			return true
	return false

## Seconds since geyser `f` last blew (for the burst on screen).
static func since_eruption(f: Dictionary, t := clock) -> float:
	return fposmod(t + f.phase, GEYSER_PERIOD)
