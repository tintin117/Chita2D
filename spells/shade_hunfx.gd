extends RefCounted
## Author: Trieu Lai
## The Shade's effects, drawn with the hun0fx pack (stylized, smooth) in place of the painted streak and the pixel burst:
##  - dagger: a thin green blade riding on the projectile (Pierce_Nature; a crit dagger and a Fan knife are the same, sized)
##  - hit: the flash where a dagger lands (Hit_01_Nature)
##  - fan knife: a Dark Spear thrust per Fan of Knives blade, with the Dark Spear hit where it lands
## Same rules as the other heroes: the class colour (Hero basic_color, mint green), a low bloom, dimmed layers, floor pieces
## under everything standing on them and only the hit flash above.

const MageFx := preload("res://spells/mage_fx.gd")
const KnightFx := preload("res://spells/knight_fx.gd")
const IDS := ["Pierce_Nature", "Hit_01_Nature", "Shade_Spear", "Skill_DarkSpear_Hit", "Slash_ring_nature"]

const HIT := "shade_dagger"          ## the hit kinds: the victim impact is hun0fx (play_custom_impact)
const CRIT_HIT := "shade_crit"
const RING_HIT := "shade_ring"          ## ... of a Blade Ring tick (a small hit flash)
const FAN_HIT := "shade_fan"            ## ... of a Fan of Knives blade (Dark Spear hit)

const GLOW := 0.15
const INTENSITY := 0.6
const SAT := 0.25
const HUE := 0.0
const PPM_DAGGER := 9.0
const DAGGER_TEMPO := 0.3     ## the effect plays a thrust and a burst: slowed, a whole flight stays in the "thrust" part
const PPM_HIT := 10.0
const FAN_SAT := 0.6          ## the same saturation as the Blade Ring, so the three read as one palette
const HUE_FAN := -120.0   ## the Dark Spear is purple (~285 deg) -> mint green (~150)
const PPM_RING := 31.2        ## Slash_ring_nature is ~ 2 m across: scaled so its blades sit on the ring radius
const PPM_FAN := 10.8
const PPM_FAN_HIT := 12.0
const FAN_TEMPO := 3.0   ## the pack maximum: the spear builds up late in the effect, so this shows it over the last part of the flight

static func is_impact(kind: String) -> bool:
	return kind in [HIT, CRIT_HIT, FAN_HIT, RING_HIT]

static func _tint(fx: HunFX2D, sat := SAT) -> HunFX2D:
	fx.hue_shift = HUE
	fx.saturation = sat
	fx.intensity = INTENSITY
	if fx._env:
		fx._env.glow_intensity *= GLOW
	return fx

static func warm() -> void:
	HunFXEffect.preload_effects(IDS)

## The dagger, a child of the projectile; `size` 1 = a normal throw. The caller turns it (rotation) to the flight.
static func dagger(proj: Node2D, size := 1.0, fan := false) -> HunFX2D:
	if fan:
		var sp := _tint(MageFx.play("Shade_Spear", proj, Vector2.ZERO, PPM_FAN * size, HunFX2D.View.TOP_DOWN, 512, FAN_TEMPO))
		sp.hue_shift = HUE_FAN
		sp.saturation = FAN_SAT
		sp.intensity = 0.85
		sp.auto_free = false
		sp.z_index = 4
		return sp
	var fx := _tint(MageFx.play("Pierce_Nature", proj, Vector2.ZERO, PPM_DAGGER * size, HunFX2D.View.TOP_DOWN, 512, DAGGER_TEMPO))
	fx.auto_free = false
	fx.z_index = 4
	return fx

## The flash where a dagger stops or lands; `size` 1 = a normal throw.
static func hit(parent: Node, at: Vector2, size := 1.0, fan := false) -> void:
	if fan:
		var h := _tint(MageFx.play("Skill_DarkSpear_Hit", parent, at, PPM_FAN_HIT * size, HunFX2D.View.THREE_QUARTER, 512))
		h.hue_shift = HUE_FAN
		h.saturation = FAN_SAT
		h.intensity = 1.1
		h.z_index = 18
		return
	_tint(MageFx.play("Hit_01_Nature", parent, at, PPM_HIT * size, HunFX2D.View.THREE_QUARTER, 512)).z_index = 18

## The Blade Ring's blades: a loop on the floor layer under the Shade (z -1, so he stands on it, not under it), laid on the
## 2:1 ground. The caller stops it before the ring ends.
static func ring(ring_node: Node2D, radius: float) -> HunFX2D:
	var fx := _tint(MageFx.play("Slash_ring_nature", ring_node, Vector2(0, 14), PPM_RING * radius / 120.0, HunFX2D.View.TOP_DOWN, 1024), 1)
	fx.intensity = 0.65
	fx.auto_free = false
	fx.scale.y *= KnightFx.GROUND_SCALE.y
	fx.z_as_relative = false
	fx.z_index = -1
	return fx
