extends RefCounted
## Author: Trieu Lai
## The Rogue's skill effects, drawn with the hun0fx pack (stylized, smooth) in place of the pixel sheets:
##  - stab: a thin silver thrust along the swing (Pierce_normal)
##  - hit: the flash on whoever is stabbed or rushed through (Hit_01_normal)
##  - blink: Shadow Rush's vanish and arrival bursts (Combo_Teleport)
##  - smoke: the Smoke Screen cloud (AOE_01_Poison_loop, a dark smoke loop), laid on the 2:1 ground like the other zones
## Same rules as the Knight and Mage: the Rogue's class colour (lavender, Hero basic_color ~245 deg) for the tint, a low bloom
## and dimmed layers (the pack's HDR layers run up to 4.6), floor-level pieces under everything standing on them and only the
## hit flash above, ground pieces squashed 2:1.

const MageFx := preload("res://spells/mage_fx.gd")
const KnightFx := preload("res://spells/knight_fx.gd")
const IDS := ["Pierce_normal", "Hit_01_normal", "Combo_Teleport", "AOE_01_Poison_loop"]

const GLOW := 0.15          ## share of the pack's bloom kept
const INTENSITY := 0.7      ## brightness of the HDR layers
const SAT := 0.55
const HUE_STAB := 0.0       ## Pierce_normal is white/silver: nothing to rotate
const HUE_HIT := 30.0       ## Hit_01_normal is blue (~215 deg) -> lavender
const HUE_BLINK := -38.0    ## Combo_Teleport is magenta (~300 deg); -55 landed on a saturated blue, -38 + low saturation reads lavender
const SAT_BLINK := 0.25
const HUE_SMOKE := 125.0    ## the poison loop is green (~120 deg) -> lavender

const PPM_STAB := 14.0
const STAB_SHIFT := 40.0   ## the thrust starts ~44 px behind its origin: move it forward so it leaves the Rogue and ends at the reach (112)
const PPM_HIT := 12.0
const PPM_BLINK := 12.0
const PPM_SMOKE := 50.0

static func _tint(fx: HunFX2D, hue: float, sat := SAT) -> HunFX2D:
	fx.hue_shift = hue
	fx.saturation = sat
	fx.intensity = INTENSITY
	if fx._env:
		fx._env.glow_intensity *= GLOW   # this instance's own copy of the pack environment
	return fx

static func warm() -> void:
	HunFXEffect.preload_effects(IDS)

## The thrust, from the Rogue toward `dir`.
static func stab(parent: Node, at: Vector2, dir: Vector2) -> void:
	var fx := _tint(MageFx.play("Pierce_normal", parent, at + Vector2(0, -16) + dir * STAB_SHIFT, PPM_STAB, HunFX2D.View.TOP_DOWN, 512), HUE_STAB)
	fx.rotation = dir.angle() + PI / 2.0
	fx.z_index = 6

## The flash on a victim.
static func hit(parent: Node, at: Vector2, rush := false) -> void:
	_tint(MageFx.play("Hit_01_normal", parent, at, PPM_HIT * (1.25 if rush else 1.0), HunFX2D.View.THREE_QUARTER, 512), HUE_HIT).z_index = 18

## Shadow Rush: a burst where the Rogue vanishes and where it lands (the afterimages along the line are the trail).
static func blink(parent: Node, from: Vector2, to: Vector2) -> void:
	for p in [from, to]:
		var b := _tint(MageFx.play("Combo_Teleport", parent, p + Vector2(0, 8), PPM_BLINK, HunFX2D.View.THREE_QUARTER, 512), HUE_BLINK, SAT_BLINK)
		b.z_index = 6

## The Smoke Screen cloud: a loop that lives on `cloud`; the caller stops it a moment before the cloud ends.
static func smoke(cloud: Node2D, radius: float) -> HunFX2D:
	var fx := MageFx.play("AOE_01_Poison_loop", cloud, Vector2.ZERO, PPM_SMOKE * radius / 200.0, HunFX2D.View.TOP_DOWN, 1024)
	fx.auto_free = false
	_tint(fx, HUE_SMOKE, 0.8)
	fx.scale.y *= KnightFx.GROUND_SCALE.y
	return fx
