extends RefCounted
## Author: Trieu Lai
## The Paladin's effects, drawn with the hun0fx pack (stylized, smooth) in place of the pixel rings, sparks and painted wings:
##  - burst: Purify's holy burst on the 2:1 ground, one Slash_Burst_Holy that spans the sweep out and back
##  - hit: the flash on a foe crossed by the burst (Slash_Hit_holy)
##  - shield: Guardian Grace's wings and shield around him for the whole status (Skill_DivineShield, a loop)
## Same rules as the other heroes: class colour (cream-gold), low bloom, floor pieces under everything, only hit flashes above.

const MageFx := preload("res://spells/mage_fx.gd")
const IDS := ["Slash_Burst_Holy", "Slash_Hit_holy", "Skill_DivineShield", "Combo_GuardianAngel", "AOE_01_Light_loop", "Paladin_Hammer", "Paladin_HammerHit"]

const GLOW := 0.15
const INTENSITY := 0.7
const SAT := 0.5
const HUE := -12.0
const HUE_SHIELD := 8.0

const PPM_BURST := 8.0      ## tuned so the burst spans Purify's radius
const PPM_HIT := 12.0
const PPM_SHIELD := 24.0     ## bigger than the Paladin: an ultimate
const PPM_FLASH := 16.0
const PPM_RING := 22.0
const PPM_HAMMER := 12.0
const PPM_HAMMER_HIT := 8.0
const GROUND_SQUASH := 0.58 ## Purify's hit ellipse

static func _tint(fx: HunFX2D, hue := HUE, sat := SAT) -> HunFX2D:
	fx.hue_shift = hue
	fx.saturation = sat
	fx.intensity = INTENSITY
	if fx._env:
		fx._env.glow_intensity *= GLOW
	return fx

static func warm() -> void:
	HunFXEffect.preload_effects(IDS)

## Purify: the burst, a child of `parent` (the pulse), laid flat on the ground under everything.
static func burst(parent: Node2D) -> HunFX2D:
	var fx := _tint(MageFx.play("Slash_Burst_Holy", parent, Vector2.ZERO, PPM_BURST, HunFX2D.View.TOP_DOWN, 768))
	fx.intensity = 0.5   # a big flat burst: kept quiet so it does not wash the ground
	fx.scale.y *= GROUND_SQUASH
	return fx

## The flash on a foe the burst crosses.
static func hit(parent: Node, at: Vector2) -> void:
	_tint(MageFx.play("Slash_Hit_holy", parent, at, PPM_HIT, HunFX2D.View.THREE_QUARTER, 512)).z_index = 18

## The Hammer in flight: the glowing hammer cut out of Skill_HolyJustice (Paladin_Hammer), a child of the Hammer; the caller spins it.
static func hammer(parent: Node2D) -> HunFX2D:
	var fx := MageFx.play("Paladin_Hammer", parent, Vector2.ZERO, PPM_HAMMER, HunFX2D.View.THREE_QUARTER, 512, 3.0)   # fast: the hammer must be there from the throw, the effect fades it in slowly
	fx.auto_free = false
	fx.intensity = 0.85
	fx.saturation = 0.9
	if fx._env:
		fx._env.glow_intensity *= GLOW
	return fx

## Where the Hammer strikes: the impact of Skill_HolyJustice without the hammer or the crater (Paladin_HammerHit).
static func hammer_hit(parent: Node, at: Vector2) -> void:
	var fx := MageFx.play("Paladin_HammerHit", parent, at, PPM_HAMMER_HIT, HunFX2D.View.THREE_QUARTER, 768)
	fx.z_index = 18
	fx.intensity = 0.7
	fx.saturation = 0.85
	if fx._env:
		fx._env.glow_intensity *= 0.1

## Guardian Grace: the ultimate. Wings and shield (Skill_DivineShield, turned to show its face from every side of the
## screen), a flash of light as it opens (Combo_GuardianAngel) and a holy ring on the floor, for `secs`; all of it dies
## down before the status ends.
static func shield(caster: Node2D, secs: float) -> void:
	var fx := _tint(MageFx.play("Skill_DivineShield", caster, Vector2(0, -34), PPM_SHIELD, HunFX2D.View.THREE_QUARTER, 1024), HUE_SHIELD, 0.6)
	fx.auto_free = false
	fx.z_index = 3
	var turner := Turner.new()   # keeps the wings turned with the hero: the side he looks to, TURN degrees
	turner.caster = caster
	turner.fx = fx
	fx.add_child(turner)
	var flash := _tint(MageFx.play("Combo_GuardianAngel", caster, Vector2(0, -30), PPM_FLASH, HunFX2D.View.THREE_QUARTER, 1024), HUE_SHIELD, 0.6)
	flash.z_index = 4
	var ring := _tint(MageFx.play("AOE_01_Light_loop", caster, Vector2(0, 12), PPM_RING, HunFX2D.View.TOP_DOWN, 768))
	ring.auto_free = false
	ring.intensity = 1.0
	ring.scale.y *= GROUND_SQUASH
	ring.z_as_relative = false
	ring.z_index = -1
	var t := caster.get_tree().create_timer(maxf(secs - 0.5, 0.1))
	t.timeout.connect(func() -> void:
		for f in [fx, ring]:
			if is_instance_valid(f):
				f.stop()
		caster.get_tree().create_timer(1.0).timeout.connect(func() -> void:
			for f in [fx, ring]:
				if is_instance_valid(f):
					f.queue_free()))

## Keeps the wings turned with the hero's side. Yaw 0 shows the wings face-on to the camera (they are symmetric), so the
## effect is swung TURN degrees toward the side he looks to: looking right turns it one way, looking left the other, and
## straight up or down stays face-on. It eases between the sides so a change of facing does not pop.
class Turner extends Node:
	const FACE: Array[Vector2] = [Vector2(1, 1), Vector2.DOWN, Vector2(-1, 1), Vector2.LEFT, Vector2(-1, -1), Vector2.UP, Vector2(1, -1), Vector2.RIGHT]   ## SheetFrames order: SE, S, SW, W, NW, N, NE, E
	const TURN := 25.0   ## degrees
	var caster: Node
	var fx: HunFX2D
	var _side := 0.0

	func _process(delta: float) -> void:
		if not is_instance_valid(caster) or not is_instance_valid(fx):
			queue_free()
			return
		var look := Vector2.RIGHT
		if "_dirs" in caster and "_sprite" in caster:
			var row: int = caster._dirs.find(caster._sprite.sprite_frames)
			if row >= 0:
				look = FACE[row].normalized()
		_side = move_toward(_side, clampf(look.x * 1.6, -1.0, 1.0), delta * 6.0)
		if is_instance_valid(fx.effect):
			fx.effect.transform = Transform3D(Basis(Vector3.UP, -_side * deg_to_rad(TURN)), Vector3.ZERO)
