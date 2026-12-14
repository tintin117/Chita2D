class_name Projectile extends Area2D
## Straight-line projectile. Call setup(), tweak fields, then add_child().
## Default look: a fire / ice / death streak picked from `color`. Set arrow_tex to an arrow frame folder instead.
## Spells play their frame folder once, then loop from LOOP_FROM. Arrows start there: their launch frames are only a
## tiny dark shaft, too faint to see in flight.

const SPELL := "res://assets/isometric_projecttile/Spells/%sSpell/"
const FirePx := preload("res://spells/fire_px.gd")   ## the Mage orb's pixel ball and burst
const FireFx := preload("res://spells/fire_fx.gd")
const ARROW_SCALE := Vector2(1.0, 2.0)   ## the art's shaft is only 14x2 px: stretched thicker so it reads in a fight
const ARROW_TIP := Vector2(295, 10)   ## the shaft's tip on the 512x26 arrow canvas: sits on the hitbox in every frame
const ARROW_CUT := Rect2(236, 0, 119, 26)   ## part of the canvas drawn: no pivot speck, no detached streak far ahead of the tip
const ARROW_EDGE := 2.0   ## px of dark outline: the pale streaks vanish on grass and sand without it
const EDGE_COLOR := Color(0.08, 0.05, 0.02, 0.9)
const ANIM_FPS := 30.0
const LOOP_FROM := {"Arrow": 5, "FireArrow": 2, "FireSpell": 3, "IceSpell": 5, "DeathSpell": 5}   ## frame index

var velocity := Vector2.ZERO
var damage := 10
var pierce := 0            ## extra targets it passes through
var life := 1.5
var radius := 10.0
var from_player := true
var source: Node
var silent := false          ## rapid-fire hits: no knockback / shake / hit-stop on enemies
var shove := 0.0             ## extra launch speed along the flight line, on top of the hit's own knockback
var stun := 0.0              ## stun on a hit that lands; grows toward stun_far as the shot nears stun_dist px of flight
var stun_far := 0.0
var stun_dist := 1.0
var target: Node2D           ## lock-on: steers at this foe until it dashes, phases or goes down. Cover still blocks the shot
var _flown := 0.0
var arrow_tex := ""
const MageFx := preload("res://spells/mage_fx.gd")
const RangerHunFx := preload("res://spells/ranger_hunfx.gd")
var ranger_fx := false      ## the Ranger's arrow: drawn by hun0fx (RangerHunFx), not the painted shaft
var fx_power := 0.0         ## Power Arrow: how full the draw was (0..1), sizes the hun0fx arrow and its hit
var _arrow_fx: HunFX2D
const ShadeHunFx := preload("res://spells/shade_hunfx.gd")
var shade_fx := false       ## the Shade's dagger / fan knife: drawn by hun0fx (ShadeHunFx), not the painted streak
var shade_size := 1.0       ## 1 = a dagger, smaller for a fan knife, bigger for a crit
var shade_crit := false
var shade_fan := false       ## a Fan of Knives blade: Dark Spear art and hit
var _blade_fx: HunFX2D
const ARROW_DROP_G := 140.0    ## px/s^2 of the arrow's visual sag
const ARROW_LIFT := 28.0       ## px: the arrow leaves from the bow's height, above the body centre
const ARROW_DROP_MAX := 18.0   ## px: it settles onto its shadow
var _orb_fx: Node2D   ## splash orbs: the hun0fx fireball riding on this projectile
var splash := 0.0           ## > 0: an orb. No direct hit: it bursts (this radius) on the first body it touches or when its life runs out
var trail := 0.0            ## length of a glowing streak drawn behind it (Power Shot), 0 = none
var tex_scale := 1.0
var impact_scale := 0.12    ## size of the burst where it stops
var slow := Vector2.ZERO    ## (speed multiplier, seconds) on a hit that lands (Stifling Dagger); zero = none        ## extra size of the sprite (Power Shot grows with the draw)
var _burst_done := false
const ORB_SWING := 22.0      ## orb: px the drawn fireball swings off its straight flight at mid-way (visual only)
const ORB_SNAKE := 6.0       ## orb: px of the extra snaking wobble on top of the swing
var _life0 := 0.0           ## orb: flight time at launch, for how far along the curve it is
var _side := 1.0            ## orb: which way this one swings
var fel: Node                ## Hellwalker: the caster's FelTrail; flying over it sets this bolt alight once
var _ignited := false
var basic := false          ## fired by a basic attack: its hits only flinch (Player.basic_hit)
var impetus := 0.0          ## Long Malice: + damage per px flown, added when it hits
var pull := 0.0             ## Grasping Blast: px a hit drags the victim toward the caster
var color := Color(1.0, 0.55, 0.15)
var _hit: Array[Node] = []
var _anim_t := 0.0
static var _used: Dictionary = {}   ## spell texture -> opaque rect: the head moves across the canvas, so align each frame by it

## Which of `count` frames shows `t` seconds into a flight that opened on frame `start`.
static func frame_at(t: float, count: int, loop_from: int, start := 0) -> int:
	var i := start + int(t * ANIM_FPS)
	return i if i < count else loop_from + (i - count) % (count - loop_from)

func setup(pos: Vector2, vel: Vector2, dmg: int, player_owned: bool, src: Node = null) -> Projectile:
	position = pos
	velocity = vel
	damage = dmg
	from_player = player_owned
	source = src
	return self

func _ready() -> void:
	add_to_group("projectiles")   # bots dodge these
	_life0 = maxf(life, 0.01)
	_side = 1.0 if int(absf(position.x) * 7.0 + absf(position.y) * 13.0) % 2 == 0 else -1.0   # the same on every peer
	if splash > 0.0:
		_orb_fx = MageFx.orb(self)
	if ranger_fx:
		_arrow_fx = RangerHunFx.arrow(self, fx_power)
		_arrow_fx.rotation = velocity.angle() + PI / 2.0
	if shade_fx:
		_blade_fx = ShadeHunFx.dagger(self, shade_size, shade_fan)
		_blade_fx.rotation = velocity.angle() + PI / 2.0
		_blade_fx.position = Vector2(0.0, -6.0)
	collision_layer = 8 if from_player else 16
	collision_mask = 4 | 2 | 1   # creeps, players and walls (what it flies through: see passes)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	add_child(shape)
	body_entered.connect(_on_body_entered)

func _draw() -> void:
	if ranger_fx or shade_fx:
		return   # the arrow and its streak are the hun0fx child
	if trail > 0.0:   # the streak sits behind the tip, along the flight
		draw_set_transform(Vector2.ZERO, velocity.angle(), Vector2.ONE)
		draw_line(Vector2(-trail, 0), Vector2.ZERO, Color(color, 0.25), radius * 2.2)
		draw_line(Vector2(-trail * 0.6, 0), Vector2.ZERO, Color(1, 1, 1, 0.6), 3.0)
	if splash > 0.0:   # an orb: drawn by its hun0fx child (MageFx.orb), nothing to draw here
		return
	draw_set_transform(Vector2.ZERO, velocity.angle(), Vector2.ONE)
	var glow := minf(_flown, 70.0 * tex_scale)   # a short streak in the shooter's colour: every bolt reads at a glance
	if glow > 2.0 and trail <= 0.0:
		draw_line(Vector2(-glow, 0), Vector2.ZERO, Color(color, 0.2), radius * 1.3)
		draw_line(Vector2(-glow * 0.7, 0), Vector2.ZERO, Color(color.lightened(0.45), 0.6), 3.0)
	var dir := arrow_tex
	if dir == "":
		dir = SPELL % ("Ice" if color.b > color.r else ("Death" if color.b > 0.6 else "Fire"))
	var frames := SheetFrames.seq(dir)
	var loop: int = LOOP_FROM[dir.trim_suffix("/").get_file()]
	var i := frame_at(_anim_t, frames.get_frame_count("fx"), loop, loop if arrow_tex != "" else 0)
	var tex := frames.get_frame_texture("fx", i)
	var k := (ARROW_SCALE if arrow_tex != "" else Vector2.ONE) * tex_scale
	draw_set_transform(Vector2.ZERO, velocity.angle(), k)
	if arrow_tex != "":
		var at := Rect2(Vector2(radius / k.x, 0) + ARROW_CUT.position - ARROW_TIP, ARROW_CUT.size)
		for side: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_texture_rect_region(tex, Rect2(at.position + side * ARROW_EDGE / k, at.size), ARROW_CUT, EDGE_COLOR)
		draw_texture_rect_region(tex, at, ARROW_CUT)
		return
	if not _used.has(tex):
		_used[tex] = Rect2(tex.get_image().get_used_rect())
	var r: Rect2 = _used[tex]
	draw_texture_rect_region(tex, Rect2(Vector2(radius / k.x - r.size.x, -r.size.y / 2.0), r.size), r)

## Orb: how far the drawn ball sits off the straight flight at `u` (0 launch .. 1 landing): a swing to one side that
## peaks mid-way, plus a snake that fades in and out with it. Zero at both ends.
func _orb_swing(u: float, dir: Vector2) -> Vector2:
	var arc := sin(PI * u)
	return dir.orthogonal() * (ORB_SWING * arc * _side + ORB_SNAKE * sin(TAU * 1.5 * u) * arc)

func _physics_process(delta: float) -> void:
	if target != null:
		if not is_instance_valid(target) or target.down or (target.has_method("dodging") and target.dodging()):
			target = null   # shaken off: it flies on straight and can still be sidestepped
		else:
			velocity = (target.global_position + Vector2(0, 8) - global_position).normalized() * velocity.length()
	position += velocity * delta
	_flown += velocity.length() * delta
	_anim_t += delta
	if fel != null and not _ignited and is_instance_valid(fel) and fel.covers(global_position + Vector2(0, 6)):
		_ignited = true   # it crossed his burning trail
		damage += FelTrail.IGNITE_BONUS
		color = Color(1.0, 0.55, 0.2)
		tex_scale *= 1.3
		radius += 4.0
		SheetFrames.play_once(get_parent(), global_position, SheetFrames.FX + "AoE/FireAoE/", 0, 40.0, 0.18)
	queue_redraw()   # next animation frame / the streak grows
	if _arrow_fx != null:
		# Bullet drop (visual only): the shaft sags along a falling curve and noses down;
		# the hit point and hitbox stay where they were.
		var fall := minf(0.5 * ARROW_DROP_G * _anim_t * _anim_t, ARROW_DROP_MAX)
		var vy := ARROW_DROP_G * _anim_t if fall < ARROW_DROP_MAX else 0.0
		_arrow_fx.position = Vector2(0.0, fall - ARROW_LIFT)
		_arrow_fx.rotation = (velocity + Vector2(0.0, vy)).angle() + PI / 2.0   # a locked arrow steers
	if _blade_fx != null:
		_blade_fx.rotation = velocity.angle() + PI / 2.0   # a locked dagger steers
	if _orb_fx != null:   # the winding ball: the effect rides the same swing the burst point uses
		_orb_fx.position = _orb_swing(clampf(1.0 - life / _life0, 0.0, 1.0), velocity.normalized())
	life -= delta
	if life <= 0.0:
		if splash > 0.0:
			_burst()   # an orb that reached the cursor goes off there
		else:
			queue_free()

## True for bodies it flies through: its own caster, the downed, a Shadow Step (untargetable), another player in a creep
## round (Player.pvp_off) or under a truce (Player.truce), and for a creep's arrow the other creeps.
func passes(body: Node) -> bool:
	if body == source or ("down" in body and body.down) or (body.has_method("phased") and body.phased()):
		return true
	if body is Player:
		return (from_player and body.pvp_off) or (Player.truce and is_instance_valid(source) and source is Player)
	return body is Enemy and not from_player

func _on_body_entered(body: Node) -> void:
	if passes(body):
		return
	if splash > 0.0:   # an orb bursts on the first foe or rock it meets; the burst does the damage
		_burst()
		return
	var landed := false
	if body.has_method("take_damage"):
		if body in _hit:
			return
		_hit.append(body)
		var dmg := damage + roundi(_flown * impetus)
		var from := global_position
		var toward := Vector2.ZERO
		if pull > 0.0 and is_instance_valid(source) and source is Node2D:
			toward = (source.global_position - body.global_position).normalized()
			from = body.global_position - toward * 12.0   # hit "from behind": the flinch points at the caster too
		Player.basic_hit = basic
		landed = _damage_body(body, dmg, from)
		Player.basic_hit = false
		if landed and _ignited and is_instance_valid(source):   # an ignited bolt bursts: a small blast on everyone else close by
			for e in Spell.foes(source):
				if e != body and e.global_position.distance_to(global_position) <= FelTrail.BLAST_RADIUS + 14.0:
					Player.basic_hit = basic
					e.take_damage(FelTrail.BLAST_DMG, global_position, false, source)
					Player.basic_hit = false
			SheetFrames.play_once(get_parent(), global_position, SheetFrames.FX + "AoE/FireAoE/", 0, 34.0, FelTrail.BLAST_RADIUS / 110.0).modulate = color
		if landed and toward != Vector2.ZERO:
			Spell.shove(body, toward * sqrt(2.0 * Player.KNOCK_DECEL * pull))
		if landed and slow.y > 0.0 and body.has_method("apply_slow"):
			body.apply_slow(slow.x, slow.y)
		if landed and maxf(stun, stun_far) > 0.0:
			Spell.stun(body, lerpf(stun, maxf(stun, stun_far), clampf(_flown / stun_dist, 0.0, 1.0)))
		if body == target:
			target = null   # a piercing shot flies on straight
		if shove > 0.0:
			Spell.shove(body, velocity.normalized() * shove)
		if pierce > 0:
			pierce -= 1
			return
	_finish_impact(landed)
	queue_free()

func _damage_body(body: Node, amount: int, from: Vector2) -> bool:
	var by: Node = source if is_instance_valid(source) else null   # a creep can die while its arrow flies
	var kind := "" if from_player else "creep"
	if ranger_fx:
		kind = HeroBasic.RANGER_POWER_HIT if fx_power >= 0.5 else HeroBasic.RANGER_HIT
	if shade_fx:
		kind = ShadeHunFx.CRIT_HIT if shade_crit else (ShadeHunFx.FAN_HIT if shade_fan else ShadeHunFx.HIT)
	return body.take_damage(amount, from, silent and from_player, by, kind)

func _finish_impact(landed: bool) -> void:
	if shade_fx:
		if not landed:   # a rock or the end of the line: a foe it hit already got its flash (the victim impact)
			ShadeHunFx.hit(get_parent(), global_position, shade_size, shade_fan)
		return
	if ranger_fx:
		if not landed:   # a rock or the end of the line: a foe it hit already got its flash (the victim impact)
			RangerHunFx.hit(get_parent(), global_position, fx_power)
		return
	SheetFrames.play_once(get_parent(), global_position, SheetFrames.FX + "AoE/FireAoE/", 0, 40.0, impact_scale).modulate = color.lightened(0.25)

## Orb burst: everyone hostile within `splash` takes `damage` once (the one it touched included). Runs on every peer;
## damage lands on each victim's own peer like any hit.
func _burst() -> void:
	if _burst_done:
		return
	_burst_done = true
	var u := clampf(1.0 - life / _life0, 0.0, 1.0)   # where the winding ball is drawn: it bursts where it was seen
	FireFx.orb_burst(get_parent(), position + _orb_swing(u, velocity.normalized()))   # a turbulent fireball and a spray of spark streaks (PoE2 Fireball)
	Sfx.play("fire", global_position, -3.0, 0.85)
	if is_instance_valid(source) and source is Node2D and source.is_inside_tree():
		for e in Spell.foes(source):
			if e.global_position.distance_to(global_position) <= splash + 14.0:
				Player.basic_hit = basic
				e.take_damage(damage, global_position, silent, source, FirePx.ORB_IMPACT)   # a lick of flame, not the shared flash
				Player.basic_hit = false
	queue_free()
