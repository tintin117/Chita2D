## Author: Trieu Lai
## KnightHunFx (load with preload). The Knight's skill effects from the hun0fx pack: Cleave swing, finisher, hit flash, Judgement slam.
const MageFx := preload("res://spells/mage_fx.gd")

const IDS := ["Knight_Slash", "Slash_Burst_Holy", "Hit_02_5", "Skill_HolyJustice"]
const PPM_SLASH := 27.0     ## Slash_holy ring radius ~4 m -> the old painted edge (0.74 x reach 145)
## Palette: the Knight's class colour (Hero basic_color, amber ~33 deg) instead of the pack's yellow. hue_shift is relative to each effect's own hue.
const HUE_SLASH := -40.0    ## Knight_Slash is yellow-green (~61 deg) -> amber
const HUE_GOLD := 12.0      ## holy strike layers run red-orange (~4-11) to gold (~52): a NEGATIVE shift pushes the reds past red into magenta
const GLOW := 0.15          ## share of the pack's bloom kept (glow_intensity multiplier)
const HUE_HIT := -34.0
const INTENSITY := 0.7   ## overall brightness of the HDR layers (they run up to 4.6), separate from the bloom
const SAT := 0.3   ## low saturation = near-white holy light with only an amber tint

static func _tint(fx: HunFX2D, hue: float) -> HunFX2D:
	fx.hue_shift = hue
	fx.saturation = SAT
	fx.intensity = INTENSITY
	if fx._env:
		fx._env.glow_intensity *= GLOW   # per-instance duplicate of the pack environment
	return fx

const RAISE := Vector2(0, -24)   ## the old edge is drawn at body height
const PPM_HIT := 16.0
const PPM_SLAM := 36.0      ## Skill_HolyJustice (slam radius 164)

static func warm() -> void:
	HunFXEffect.preload_effects(IDS)

## The cleave swing around the Knight, turned to `dir`.
static func cleave(parent: Node, at: Vector2, dir: Vector2, finisher: bool) -> void:
	var fx := _tint(MageFx.play("Knight_Slash", parent, at, PPM_SLASH * (1.12 if finisher else 1.0), HunFX2D.View.TOP_DOWN, 768, 1.6), HUE_SLASH)
	fx.origin = Vector2(0.5, 0.5)
	fx.global_position = at + RAISE
	fx.rotation = dir.angle() - PI / 2.0
	fx.z_index = -1   # like the old swing: under the heroes and foes, never over them
	if finisher:
		var b := _tint(MageFx.play("Slash_Burst_Holy", parent, at + RAISE + dir * 80.0, 3.5, HunFX2D.View.TOP_DOWN, 768), HUE_SLASH)
		b.origin = Vector2(0.5, 0.5)
		b.z_index = -1

static func hit(parent: Node, at: Vector2, ppm := PPM_HIT) -> void:
	_tint(MageFx.play("Hit_02_5", parent, at, ppm, HunFX2D.View.THREE_QUARTER, 512), HUE_HIT).z_index = 18

## The slam. Skill_HolyJustice opens with a falling strike that lands at IMPACT_AT seconds: it starts when the leap starts and its
## tempo makes the landing coincide with the Knight's (`lead` seconds). The falling "hammer" layers are hidden: he is the one falling.
const IMPACT_AT := 0.47
const SLAM_SHIFT := Vector2(-5, 51)

static func slam(parent: Node, at: Vector2, lead: float) -> void:
	var fx := _tint(MageFx.play("Skill_HolyJustice", parent, at, PPM_SLAM, HunFX2D.View.TOP_DOWN, 1024, IMPACT_AT / lead), HUE_GOLD)
	fx.origin = Vector2(0.5, 0.93)
	fx.position += SLAM_SHIFT   # measured (crack centroid vs the landing point): the squashed burst otherwise sits ~45 px high
	fx.z_as_relative = false
	fx.z_index = -1   # on the floor layer, like the painted slam and its telegraph: under everything standing on it
	for layer in ["Energy_A", "Energy_B", "Lightning_Arcs_A"]:
		fx.set_layer_visible(layer, false)   # the falling strike before the impact
	fx.scale.y *= KnightFx.GROUND_SCALE.y   # the ground is drawn 2:1 (like the telegraph and the hit area), so lay the burst on it
