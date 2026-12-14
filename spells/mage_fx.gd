## Author: Trieu Lai
## MageFx (load with preload: `const MageFx := preload("res://spells/mage_fx.gd")`).
## The Mage's skill effects, played by the hun0fx pack (addons/hun0fx) through HunFX2D: the Fire Orb in flight and its
## burst, the Ember Field's flames and the Meteor's rock and impact. Visual only: gameplay never reads these nodes.
## Ground effects use the top-down view so their circle is the skill's real hit circle (damage is a screen-space radius).

const IDS := ["Skill_Orb_Fire", "Blast_Fire_01", "Skill_LavaCrater", "Skill_Meteor", "Skill_Meteor_Hit", "Hit_01_Fire"]

## Pixels per metre per effect: tuned so the visible fire fills the skill's radius (see Orb / Field / Meteor consts).
const PPM_ORB := 15.0
const PPM_BURST := 6.5     ## Fire Orb burst (hit radius 68)
const PPM_FIELD := 22.0     ## Ember Field (radius 125)
const PPM_ROCK := 14.0
const PPM_IMPACT := 28.0    ## Meteor impact (radius 170)
const FIELD_SHIFT := Vector2(2, -5)    ## see lay_on_ground
const IMPACT_SHIFT := Vector2.ZERO

## Gets the effects ready in the background, so the first cast does not freeze on loading and shader compiles.
static func warm() -> void:
	HunFXEffect.preload_effects(IDS)

## How many render pixels per drawn pixel: the screen pixels one world pixel covers (window stretch x camera zoom), rounded up,
## kept within 3 and a 2048 px render so a big effect does not cost a huge texture.
static func _supersample(parent: Node, canvas: int) -> int:
	var vp := parent.get_viewport() if parent.is_inside_tree() else null
	if vp == null:
		return 1
	var s: float = (vp.get_final_transform() * vp.get_canvas_transform()).get_scale().x
	return clampi(ceili(s), 1, maxi(1, mini(3, 2048 / canvas)))

static func play(id: String, parent: Node, at: Vector2, ppm: float, view := HunFX2D.View.TOP_DOWN, canvas := 1024, tempo := 1.0) -> HunFX2D:
	var fx := HunFX2D.new()
	fx.effect_id = id
	fx.view = view
	var k := _supersample(parent, canvas)   # render at screen resolution, draw scaled back: crisp instead of a stretched small texture
	fx.pixels_per_meter = ppm * k
	fx.canvas_size = Vector2i(canvas * k, canvas * k)
	fx.scale = Vector2.ONE / float(k)
	fx.tempo = tempo
	fx.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # the project default is Nearest (pixel art); the pack is smooth painted VFX and must stay so, also under camera zoom
	parent.add_child(fx)
	fx.position = at
	return fx

## The orb in flight: a looping fireball that lives on the projectile (it is freed with it).
static func orb(proj: Node2D) -> HunFX2D:
	var fx := play("Skill_Orb_Fire", proj, Vector2.ZERO, PPM_ORB, HunFX2D.View.THREE_QUARTER, 512)
	fx.auto_free = false
	return fx

## The orb bursting at `at`.
static func orb_burst(parent: Node, at: Vector2) -> void:
	play("Blast_Fire_01", parent, at, PPM_BURST, HunFX2D.View.TOP_DOWN, 768).z_index = 6

## The Ember Field's fire (Skill_LavaCrater, a loop): centred on `zone`, a child so it goes when the field does. The caller
## stops it a moment before the field ends (HunFX2D.stop) so it dies down instead of cutting out.
static func field(zone: Node2D) -> HunFX2D:
	var fx := play("Skill_LavaCrater", zone, Vector2.ZERO, PPM_FIELD, HunFX2D.View.TOP_DOWN, 768)
	fx.auto_free = false
	return lay_on_ground(fx, FIELD_SHIFT)

## The Meteor's rock: a looping fireball that the caller moves down onto the target.
static func rock(strike: Node2D) -> HunFX2D:
	var fx := play("Skill_Meteor", strike, Vector2.ZERO, PPM_ROCK, HunFX2D.View.THREE_QUARTER, 768)
	fx.auto_free = false
	return fx

## The Meteor's impact.
static func impact(strike: Node2D) -> void:
	lay_on_ground(play("Skill_Meteor_Hit", strike, Vector2.ZERO, PPM_IMPACT, HunFX2D.View.TOP_DOWN, 1024), IMPACT_SHIFT)

## The map is drawn at 2:1 (KnightFx.GROUND_SCALE), as are the telegraphs and hit areas of the ground skills: a ground
## effect is rendered from above, squashed the same way and put on the floor layer (under everything standing on it), so it
## reads as lying on the map instead of standing up. `shift` re-centres it (measured: the squash moves the visual centre).
static func lay_on_ground(fx: HunFX2D, shift: Vector2) -> HunFX2D:
	fx.scale.y *= KnightFx.GROUND_SCALE.y
	fx.z_as_relative = false
	fx.z_index = -1
	fx.position += shift
	return fx

## A fire hit on a foe (replaces the pixel burn flash): a stylized flash at `at`, drawn above the actors.
static func hit(parent: Node, at: Vector2, ppm := 14.0) -> void:
	play("Hit_01_Fire", parent, at, ppm, HunFX2D.View.THREE_QUARTER, 512).z_index = 18
