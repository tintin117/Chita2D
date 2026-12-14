extends RefCounted
## Author: Trieu Lai
## The Sorcerer's lightning, drawn with the hun0fx pack (stylized, smooth) in place of the pixel sheets:
##  - zap: one Chain Lightning link, Sorcerer_Zap (a clone of Blast_Electricity_01 with only its Lightning_Arcs_A, elec2,
##    elec2_Burst1 and Glow_A layers, turned to strike sideways) aimed from the caster / last foe at the next
##  - field: Lightning Strike's Combo_ThunderField on the spot it hits
##  - range: the Thunderstorm's reach, AOE_01_Electricity laid on the 2:1 ground
##  - blast: Blast_Electricity_01 on every foe the storm strikes
##  - hit: the flash on a struck foe (Hit_01_Electricity)
## Same rules as the other heroes: the class colour (Hero basic_color, pale blue), a low bloom, dimmed layers, floor pieces
## under everything standing on them and only the hit flash above.

const MageFx := preload("res://spells/mage_fx.gd")
const KnightFx := preload("res://spells/knight_fx.gd")
const IDS := ["Sorcerer_Zap", "Hit_01_Electricity", "Combo_ThunderField", "AOE_01_Electricity", "Blast_Electricity_01"]

const GLOW := 0.15
const INTENSITY := 0.7
const SAT := 0.65
const HUE_BLUE := -8.0     ## the zap, field and blast are already the pack's blue: a touch toward the class blue
const HUE := -40.0          ## the pack's electric purple-white -> the Sorcerer's pale blue (~213)

const ZAP_LEN := 100.0      ## px a Sorcerer_Zap reaches at PPM_ZAP
const PPM_ZAP := 12.0
const ZAP_TEMPO := 1.0
const PPM_HIT := 17.0
const PPM_FIELD := 32.0     ## Combo_ThunderField at Lightning Strike's RADIUS
const PPM_RANGE := 70.0     ## AOE_01_Electricity scaled so its edge sits on the Thunderstorm's 320 reach
const PPM_BLAST := 30.0

static func _tint(fx: HunFX2D, sat := SAT, intensity := INTENSITY, hue := HUE) -> HunFX2D:
	fx.hue_shift = hue
	fx.saturation = sat
	fx.intensity = intensity
	if fx._env:
		fx._env.glow_intensity *= GLOW
	return fx

static func warm() -> void:
	HunFXEffect.preload_effects(IDS)

## One Chain Lightning link from `from` to `to` (positions in `parent`'s space).
static func beam(parent: Node2D, from: Vector2, to: Vector2) -> void:
	var fx := _tint(MageFx.play("Sorcerer_Zap", parent, from, PPM_ZAP, HunFX2D.View.TOP_DOWN, 1024, ZAP_TEMPO), SAT, INTENSITY, HUE_BLUE)
	fx.z_index = 6
	fx.rotation = (to - from).angle()
	var k := maxf((to - from).length(), 8.0) / ZAP_LEN   # stretched along the link; a little thicker so it stays a bolt
	fx.scale *= Vector2(k, clampf(sqrt(k), 1.0, 1.7))

## The flash on a struck foe; `small`: a chain jump's.
static func hit(parent: Node, at: Vector2, small := false) -> void:
	_tint(MageFx.play("Hit_01_Electricity", parent, at, PPM_HIT * (0.8 if small else 1.0), HunFX2D.View.THREE_QUARTER, 512)).z_index = 18

## Lightning Strike's Combo_ThunderField on the ground at `at` (`radius` world px), stopped by the caller.
static func field(parent: Node2D, at: Vector2, radius: float) -> HunFX2D:
	var fx := _tint(MageFx.play("Combo_ThunderField", parent, at, PPM_FIELD * radius / 75.0, HunFX2D.View.TOP_DOWN, 1024), SAT, INTENSITY, HUE_BLUE)
	fx.auto_free = false
	fx.scale.y *= KnightFx.GROUND_SCALE.y
	fx.z_as_relative = false
	fx.z_index = -1
	return fx

## The storm's reach over `radius` world px, laid on the 2:1 ground; the caller stops it before the storm ends.
static func range_fx(owner_node: Node2D, radius: float) -> HunFX2D:
	var fx := _tint(MageFx.play("AOE_01_Electricity", owner_node, Vector2(0, 14), PPM_RANGE * radius / 320.0, HunFX2D.View.TOP_DOWN, 1024), SAT, 1.8, -25.0)
	fx.auto_free = false
	fx.scale.y *= KnightFx.GROUND_SCALE.y
	fx.z_as_relative = false
	fx.z_index = -1
	return fx

## A Blast_Electricity_01 on the ground at `at`: each foe the storm strikes.
static func blast(parent: Node, at: Vector2) -> HunFX2D:
	var fx := _tint(MageFx.play("Blast_Electricity_01", parent, at, PPM_BLAST, HunFX2D.View.THREE_QUARTER, 768), SAT, INTENSITY, HUE_BLUE)
	fx.z_index = 7
	return fx
