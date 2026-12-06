class_name OverheadHpBar extends Node2D
## Small HP bar above a Player or Enemy (its parent). Hidden at full health, shown while damaged.
## Over a Player it also carries the status badges (Modifiers + pickup buffs) and the Stagger pips under the bar.
## Set `scale` before add_child to size it (the boss uses 2x).

const W := 44.0
const H := 6.0
const RISE := 50.0   ## px above the parent's origin (a hero/enemy is ~60 px tall)
const BADGE_R := 10.0
const BADGE_Y := -40.0   ## above the name tag
const POP_MSEC := 160.0

var _seen := {}   ## badge id -> msec it appeared, for the pop-in

func _ready() -> void:
	z_index = 50
	position = Vector2(0, -RISE * scale.y)

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var p := get_parent()
	if "down" in p and p.down:
		_seen.clear()
		return
	if p is Player:
		_draw_badges(p)
		_draw_stagger(p)
		if p.stunned() and not p.time_stopped():
			_draw_stun_stars()
	if not ("hp" in p and "max_hp" in p) or p.hp >= p.max_hp or p.hp <= 0:
		return
	var ratio := clampf(float(p.hp) / p.max_hp, 0.0, 1.0)
	var r := Rect2(-W / 2.0, 0, W, H)
	draw_rect(r.grow(1.5), Color(0.05, 0.04, 0.04, 0.9))
	var col := Color(0.35, 0.8, 0.3) if ratio > 0.5 else (Color(0.95, 0.6, 0.15) if ratio > 0.25 else Color(0.9, 0.2, 0.2))
	draw_rect(Rect2(r.position, Vector2(W * ratio, H)), col)
	draw_rect(Rect2(r.position, Vector2(W * ratio, H * 0.4)), Color(1, 1, 1, 0.18))

## Everything timed on this hero, in one row: debuffs first, then buffs.
static func entries(p: Player) -> Array:
	var out := p.mods.shown().filter(func(e: Dictionary) -> bool: return e.id != "stagger")
	for kind in Player.TIMED_BUFFS:
		if p.buffed(kind):
			out.append({"id": kind, "left": p.buff_left(kind), "total": Player.BUFF_TIMES.get(kind, Player.BUFF_TIME), "stacks": 1})
	return out

func _draw_badges(p: Player) -> void:
	var list := entries(p)
	var now := Time.get_ticks_msec()
	var pops := {}
	for e: Dictionary in list:
		if not _seen.has(e.id):
			_seen[e.id] = now
		pops[e.id] = 1.0 - clampf((now - _seen[e.id]) / POP_MSEC, 0.0, 1.0)
	for id in _seen.keys():   # gone: forget it, so it pops again next time
		if not list.any(func(e: Dictionary) -> bool: return e.id == id):
			_seen.erase(id)
	StatusIcons.row(self, Vector2(0, BADGE_Y), BADGE_R, list, pops)

## Stars circling a stunned head (here and not on the Player: this layer is drawn over the sprite).
func _draw_stun_stars() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for k in 3:
		var a := t * 5.0 + k * TAU / 3.0
		var back := sin(a) < 0.0
		StatusIcons.glyph(self, "stun", Vector2(cos(a) * 24.0, 22.0 + sin(a) * 6.0), 6.0 if back else 8.5, Color(1.0, 0.9, 0.35, 0.6 if back else 1.0))

## Stagger: one pip per stack under the bar; all three lit and pulsing red = Off-Balance.
func _draw_stagger(p: Player) -> void:
	var n := p.stagger
	if n <= 0:
		return
	var full := n >= Player.STAGGER_MAX
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.02)
	for i in Player.STAGGER_MAX:
		var c := Vector2((i - (Player.STAGGER_MAX - 1) / 2.0) * 11.0, H + 7.0)
		var diamond := PackedVector2Array([c + Vector2(0, -5), c + Vector2(4, 0), c + Vector2(0, 5), c + Vector2(-4, 0)])
		draw_colored_polygon(diamond, Color(0, 0, 0, 0.85))
		var lit := i < n
		var col := Color(1.0, 0.25 + 0.3 * pulse, 0.2) if full else Color(1.0, 0.7, 0.3)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -3.5), c + Vector2(2.8, 0), c + Vector2(0, 3.5), c + Vector2(-2.8, 0)]), col if lit else Color(0.3, 0.28, 0.3))
