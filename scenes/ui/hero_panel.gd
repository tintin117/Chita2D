class_name HeroPanel extends Control
## Combat HUD kit bar, built to the prototype's #hud .bar: a see-through plate at the bottom centre with the portrait
## (96), four 70 px skill tiles (LMB, RMB, passive, ult) with key caps hanging under them, a 296 x 24 health bar with a
## white ghost that drains after 350 ms, and the dash pips with their key. Hover a tile for the prototype's tooltip.
## PvE also shows level, XP and gear. Hud.add_player creates one per player (two share the bottom edge).

const CU := preload("res://scripts/ui/chita_ui.gd")
const T := preload("res://scripts/ui/chita_theme.gd")

const PAD_L := 14.0
const PAD_T := 12.0
const PAD_R := 14.0
const PAD_B := 16.0
const PORT := 96.0
const COL_GAP := 12.0
const SLOT := 70.0
const SLOT_GAP := 8.0
const MIN_SLOTS_W := 304.0        ## four tiles; a hero with fewer keeps the same bar
const HP_W := 296.0
const HP_H := 24.0
const HP_DROP := 22.0             ## from the tiles to the health bar (room for the key caps)
const DASH_DROP := 10.0
const DASH_ROW := 20.0
const CHIP := 24.0                ## Draft Rounds: one owned item above the bar
const MARGIN := 16.0              ## px above the bottom edge
const BAR_A := 0.58
const GLASS := preload("res://scripts/ui/glass.gdshader")
const UI_SCALE := 0.6            ## the whole bar is drawn at 60% size to leave the screen free; its tooltip stays full size
const PASSIVE_COLOR := ArenaUi.PASSIVE_COLOR
const GOLD := ArenaUi.GOLD
const READY_FLASH := 0.3
const NO_TIME := 0.3
const TIP_W := 300.0
const HINTS_DASH := ["Space", "LB"]
const TYPES := ["Basic attack", "Skill", "Passive", "Ultimate"]
const PAL_ULT := [Color("#0d5a70"), Color("#127f9b"), Color("#1ea8c4"), Color("#44d0dc"), Color("#8ff0e8")]
const PAL_FULL := [Color("#8a5a14"), Color("#b9801f"), Color("#d99a2c"), Color("#f0b545"), Color("#ffd982")]
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

var player: Player
var side := 0                      ## 0 = centred (one player); -1 / 1 = left / right of centre (two on one screen)
var _portrait: Texture2D
var _gear_icons: Array[Texture2D] = []
var _hooked := false
var _last_hp := -1
var _ghost := 1.0                  ## health fraction the white ghost has drained down to
var _ghost_wait := 0.0
var _ghost_rate := 0.0
var _hit_t := 0.0                  ## portrait flash + health-bar shake after a hit
var _prev_cd := {}                 ## column -> cooldown last frame (a jump up = cast, to zero = ready)
var _flash := {}                   ## column -> seconds of "ready" flash left
var _no := {}                      ## column (or "dash") -> seconds of refusal shake left
var _press := {}                   ## column -> seconds the tile stays sunk after a cast
var _ul_v := 0.0                   ## the displayed ult level, easing toward the real one
var _ul_img: Image
var _ul_tex: ImageTexture
var _ul_fr := -1
var _ul_last_v := -1.0
var _tip_cache := {}

func _ready() -> void:
	size = Vector2(PAD_L + PORT + COL_GAP + maxf(slots_width(), MIN_SLOTS_W) + PAD_R, PAD_T + SLOT + HP_DROP + HP_H + DASH_DROP + DASH_ROW + PAD_B)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	scale = Vector2(UI_SCALE, UI_SCALE)
	var glass := ColorRect.new()   # the prototype's backdrop-filter: blur(9px) under rgba(26,44,58,.58)
	glass.size = size
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = GLASS
	mat.set_shader_parameter("rect_size", size)
	mat.set_shader_parameter("tint", Color(T.SLATE, BAR_A))
	glass.material = mat
	add_child(glass)
	for slot: String in Item.SLOTS:
		_gear_icons.append(ArenaUi.gear_icon(slot))

func slots_width() -> float:
	var n := columns().size() if player != null else 4
	return n * SLOT + (n - 1) * SLOT_GAP

func _slots_x() -> float:
	return PAD_L + PORT + COL_GAP

func _hp_rect() -> Rect2:
	return Rect2(_slots_x(), PAD_T + SLOT + HP_DROP, HP_W, HP_H)

func _dash_rect() -> Rect2:
	var hp := _hp_rect()
	return Rect2(hp.position.x, hp.end.y + DASH_DROP, HP_W, DASH_ROW)

## Index into columns() of the skill tile under `at` (panel coordinates), -1 when there is none.
func column_at(at: Vector2) -> int:
	for c in columns().size():
		if column_rect(c).has_point(at):
			return c
	return -1

## A skill tile's box, in panel coordinates.
func column_rect(c: int) -> Rect2:
	return Rect2(_slots_x() + c * (SLOT + SLOT_GAP), PAD_T, SLOT, SLOT)

func _process(delta: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	var w := size.x * UI_SCALE
	var x := (vp.x - w) / 2.0
	if side != 0:
		x = vp.x / 2.0 + (8.0 if side > 0 else -w - 8.0)
	position = Vector2(x, vp.y - size.y * UI_SCALE - MARGIN).round()
	if not is_instance_valid(player):
		return
	if not _hooked and player.prog != null:
		_hooked = true
		player.refused.connect(_on_refused)
		player.prog.leveled_up.connect(func(lv: int) -> void: LevelUpPicker.request(get_tree(), player, lv))
	_track(delta)
	queue_redraw()

## Cooldown edges (cast / ready), the health ghost, the hit flash and the ult water level.
func _on_refused(slot: int) -> void:
	var key: Variant = "dash"
	if slot >= 0:
		var cols := columns()
		key = cols.find(slot)
		if key < 0:
			return
	_no[key] = NO_TIME
	Sfx.play("bomb_tick", Vector2.INF, -2.0, 0.55)

## @keyframes no: left, right, a little left, rest (four steps over 0.3 s).
func _no_dx(key: Variant) -> float:
	var left: float = _no.get(key, 0.0)
	if left <= 0.0:
		return 0.0
	return [-6.0, 6.0, -3.0, 0.0][clampi(int((1.0 - left / NO_TIME) * 4.0), 0, 3)]

func _track(delta: float) -> void:
	for k in _no.keys():
		_no[k] = maxf(float(_no[k]) - delta, 0.0)
	if player.max_hp > 0:
		var frac := clampf(float(player.hp) / player.max_hp, 0.0, 1.0)
		if _last_hp >= 0 and player.hp < _last_hp:
			_hit_t = 0.25
			_ghost_wait = 0.35
			_ghost_rate = 0.0
		_last_hp = player.hp
		if frac >= _ghost:
			_ghost = frac
		elif _ghost_wait > 0.0:
			_ghost_wait -= delta
			if _ghost_wait <= 0.0:
				_ghost_rate = (_ghost - frac) / 0.5
		else:
			_ghost = move_toward(_ghost, frac, maxf(_ghost_rate, 0.0001) * delta)
	_hit_t = maxf(_hit_t - delta, 0.0)
	for c in columns().size():
		var col: Variant = columns()[c]
		if col is String or col == Player.ULT_SLOT:
			continue
		var i: int = col
		var now: float = player.cooldowns[i]
		var before: float = _prev_cd.get(c, 0.0)
		if before > 0.0 and now <= 0.0:
			_flash[c] = READY_FLASH
		elif now > before + 0.05 and before <= 0.01:
			_press[c] = 0.09
		_prev_cd[c] = now
		_flash[c] = maxf(_flash.get(c, 0.0) - delta, 0.0)
		_press[c] = maxf(_press.get(c, 0.0) - delta, 0.0)
	var goal := player.ult_fraction()
	var d := goal - _ul_v
	_ul_v = goal if absf(d) < 0.003 else _ul_v + d * minf(1.0, delta * 2.8)

func _text(font: Font, pos: Vector2, s: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(font, pos, s, align, width, px, 4, T.INK)
	draw_string(font, pos, s, align, width, px, col)

## Baseline that centres text of `px` vertically in a box starting at `top`, `h` tall.
func _mid(font: Font, top: float, h: float, px: int) -> float:
	return top + h / 2.0 + (font.get_ascent(px) - font.get_descent(px)) / 2.0

func _draw() -> void:
	if not is_instance_valid(player) or player.prog == null:
		return
	CU.draw_plate(self, Rect2(Vector2.ZERO, size), 0.0)   # frame only; the blurred glass is the child behind
	_draw_portrait()
	_draw_skills()
	_draw_hp()
	_draw_dash()
	_draw_build()
	if not player.online:
		_draw_progression()
	_draw_tooltip()

func _draw_portrait() -> void:
	if _portrait == null:
		var color: String = Player.TEAM_SPRITES[player.team] if player.team >= 0 else Player.COLORS[player.player_index % Player.COLORS.size()]
		_portrait = ArenaUi.portrait(player.hero, color)
	var r := Rect2(PAD_L, PAD_T, PORT, PORT)
	var tint := Color(0.35, 0.35, 0.35) if player.down else Color.WHITE
	if _hit_t > 0.125:   # hitf: brightness spike on the first half, in two steps
		tint = Color(2.4, 1.5, 1.2)
	draw_rect(r, T.DEEP)
	draw_texture_rect(_portrait, r, false, tint)
	draw_rect(r, T.INK, false, 3.0)
	draw_rect(Rect2(r.position + Vector2(1.5, 1.5), r.size - Vector2(3, 3)), T.INK, false, 3.0)

## Level and XP, and the gear row above the bar (PvE).
func _draw_progression() -> void:
	var r := Rect2(PAD_L, PAD_T, PORT, PORT)
	var need := player.prog.xp_to_next()
	var ratio := 1.0 if need == 0 else float(player.prog.xp) / need
	draw_rect(Rect2(r.position.x + 3, r.end.y - 7, (PORT - 6) * ratio, 4), Color("#8ecad1"))
	_text(T.DISPLAY, r.position + Vector2(6, PORT - 12), "LV %d" % player.prog.level, 14, T.GOLD)
	for i in Item.SLOTS.size():
		var slot := Rect2(PAD_L + i * 22.0, -26.0, 20, 20)
		var item: Item = player.equipment.get(Item.SLOTS[i])
		draw_rect(slot, T.INK)
		draw_texture_rect(_gear_icons[i], slot.grow(-2), false, Color.WHITE if item else Color(1, 1, 1, 0.3))
		if item:
			draw_rect(slot, item.color(), false, 1.0)
	if player.prog.skill_points > 0:
		_text(T.TEXT_700, Vector2(PAD_L + 70, -11), "Skill points: %d  [Tab]" % player.prog.skill_points, 14, T.LIME)

## Draft Rounds: everything bought, as small chips above the bar (initials, with the level in gold).
func _draw_build() -> void:
	var x := PAD_L
	for id: String in player.build:
		var r := Rect2(x, -CHIP - 6.0 - (28.0 if not player.online else 0.0), CHIP, CHIP)
		var color := Draft.color(id)
		draw_rect(r, Color(T.INK, 0.9))
		draw_rect(r.grow(-2), Color(color, 0.25))
		_text(T.TEXT_700, r.position + Vector2(0, 16), Draft.short_name(id), 12, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, CHIP)
		draw_rect(r, color, false, 1.0)
		for k in int(player.build[id]):
			draw_rect(Rect2(r.position + Vector2(3 + k * 7.0, CHIP - 5.0), Vector2(5, 3)), GOLD)
		x += CHIP + 2.0

func _draw_hp() -> void:
	var bar := _hp_rect()
	if _hit_t > 0.0:   # .hp.shk: four steps side to side
		bar.position.x += [3.0, -3.0, 2.0, -1.0][clampi(int((0.25 - _hit_t) / 0.0625), 0, 3)]
	var ratio := clampf(float(player.hp) / maxf(player.max_hp, 1), 0.0, 1.0)
	draw_rect(bar.grow(3), T.INK)
	draw_rect(bar, Color("#2a1418"))
	draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * _ghost), bar.size.y)), Color(1, 1, 1, 0.2))
	var w := roundf(bar.size.x * ratio)
	draw_rect(Rect2(bar.position, Vector2(w, bar.size.y)), T.HP)
	draw_rect(Rect2(bar.position, Vector2(w, roundf(bar.size.y * 0.3))), Color("#ff8a90"))
	if player.shield_hp > 0 and player.buffed("shield"):
		var shield := clampf(float(player.shield_hp) / player.max_hp, 0.0, 1.0)
		draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * shield), 4)), Color(0.92, 0.96, 1.0))
	var text := "DOWN" if player.down else "%d / %d" % [player.hp, player.max_hp]
	_text(T.DISPLAY, Vector2(bar.position.x, _mid(T.DISPLAY, bar.position.y, bar.size.y, 16)), text, 16, T.CREAM, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x)

## One pip per dash, filling while it recharges, then the Space key.
func _draw_dash() -> void:
	var row := _dash_rect()
	row.position.x += _no_dx("dash")
	var hint: String = HINTS_DASH[0 if player.online else player.player_index % 2]
	var key_w := _cap_width(hint, 12)
	if player.burdened():
		var label := "ROYAL ROAR" if player.roar_cd <= 0.0 else "ROAR  %.1fs" % player.roar_cd
		_text(T.DISPLAY, row.position + Vector2(0, 15), label, 14, GOLD)
		_draw_cap(Vector2(row.end.x - key_w, row.position.y), hint, 12, 20.0, 3.0)
		return
	var gap := 6.0
	var pip_w := (row.size.x - gap * Player.MAX_DASH - key_w) / Player.MAX_DASH
	for i in Player.MAX_DASH:
		var r := Rect2(row.position.x + i * (pip_w + gap), row.position.y + (row.size.y - 12.0) / 2.0, pip_w, 12.0)
		draw_rect(r, T.INK)
		var fill := 1.0 if i < player.dash_charges else 0.0
		if i == player.dash_charges:
			fill = clampf(1.0 - player.dash_recharge / Player.DASH_RECHARGE, 0.0, 1.0)
		draw_rect(Rect2(r.position + Vector2(3, 3), Vector2((pip_w - 6.0) * fill, 6.0)), T.ALLY)
	_draw_cap(Vector2(row.end.x - key_w, row.position.y), hint, 12, 20.0, 3.0)

func _cap_width(label: String, px: int) -> float:
	return maxf(26.0 if px >= 13 else 0.0, T.DISPLAY.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 14.0)

## The prototype's .key: cream cap, a darker lip, a 2px ink edge.
func _draw_cap(at: Vector2, label: String, px: int, h: float, lip: float) -> void:
	var w := _cap_width(label, px)
	var r := Rect2(at, Vector2(w, h))
	draw_rect(r, T.INK)
	draw_rect(r.grow(-2), T.CREAM)
	draw_rect(Rect2(r.position + Vector2(2, h - 2 - lip), Vector2(w - 4, lip)), Color("#b9ae8c"))
	draw_string(T.DISPLAY, Vector2(r.position.x, _mid(T.DISPLAY, r.position.y, h - 3.0, px)), label, HORIZONTAL_ALIGNMENT_CENTER, w, px, T.INK)

## The kit as the player knows it: LMB, RMB, PASSIVE (no button), ULT. Column -> what it shows.
func columns() -> Array:
	var out: Array = [0, 1]
	if player.hero.passive_name != "" or _drop_kit():
		out.append("passive")
	if player.spells.size() > Player.ULT_SLOT or _drop_kit():
		out.append(Player.ULT_SLOT)
	return out

## The Bonker (Friendslop, Draft Rounds): the passive and ult columns are always there, empty until something fills them.
func _drop_kit() -> bool:
	return player.hero != null and player.hero.id == "bonker"

## The part of a square tile still on cooldown: a clockwise sweep from 12 o'clock, `frac` (0..1) of the turn left.
static func sweep_points(r: Rect2, frac: float) -> PackedVector2Array:
	var start := -PI / 2.0 + TAU * (1.0 - clampf(frac, 0.0, 1.0))
	var end := PI * 1.5
	var angles: Array[float] = [start]
	for corner: float in [-PI / 4.0, PI / 4.0, PI * 0.75, PI * 1.25]:
		if corner > start + 0.001:
			angles.append(corner)
	angles.append(end)
	var centre := r.get_center()
	var out := PackedVector2Array([centre])
	for a in angles:
		var d := Vector2.from_angle(a)
		out.append(centre + d * (r.size.x / 2.0 / maxf(absf(d.x), absf(d.y))))
	return out

## One skill tile: slate plate with an ink frame and a lip, the icon, the cooldown sweep and its number.
func _draw_tile(r: Rect2, deep := false) -> void:
	draw_rect(r, T.DEEP if deep else T.SLATE2)
	draw_rect(Rect2(r.position + Vector2(3, SLOT - 6), Vector2(SLOT - 6, 3)), Color(0, 0, 0, 0.3))
	draw_rect(r, T.INK, false, 3.0)
	draw_rect(Rect2(r.position + Vector2(1.5, 1.5), r.size - Vector2(3, 3)), T.INK, false, 3.0)

func _draw_icon(r: Rect2, tex: Texture2D, alpha := 1.0) -> void:
	draw_texture_rect(tex, Rect2(r.position + Vector2(11, 9), Vector2(48, 48)), false, Color(1, 1, 1, alpha))

func _draw_cooldown(r: Rect2, left: float, total: float) -> void:
	if left <= 0.0:
		return
	var inner := r.grow(-3)
	var frac := clampf(left / maxf(total, 0.01), 0.0, 1.0)
	var shade := Color(5 / 255.0, 12 / 255.0, 18 / 255.0, 0.78)
	if frac >= 0.995:
		draw_rect(inner, shade)
	elif frac > 0.01:
		draw_colored_polygon(sweep_points(inner, frac), shade)
	if total >= 1.0:   # fast basics sweep without a number
		_text(T.DISPLAY, Vector2(r.position.x, _mid(T.DISPLAY, r.position.y, r.size.y, 26)), str(ceili(left)), 26, T.CREAM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

func _draw_skills() -> void:
	var hints: Array = Hud.HINTS[0 if player.online else player.player_index % 2]
	var cols := columns()
	for c in cols.size():
		var base := column_rect(c)
		var r := base
		if _press.get(c, 0.0) > 0.0:
			r.position.y += 3.0
		r.position.x += _no_dx(c)
		if cols[c] is String:
			_draw_passive(r)
			continue
		var i: int = cols[c]
		if i == Player.ULT_SLOT:
			_draw_ult(r)
			_draw_cap(Vector2(r.get_center().x - _cap_width(hints[i], 13) / 2.0, r.end.y - 9.0), hints[i], 13, 22.0, 4.0)
			continue
		_draw_tile(r)
		var spell: Spell = player.spells[i] if i < player.spells.size() else null
		if player.weapon_active(i):
			_draw_weapon(i, r)
		elif spell:
			_draw_icon(r, ArenaUi.skill_icon(player.hero, i))
		_draw_cooldown(r, player.cooldowns[i], player.cooldown_max[i])
		_draw_ready_flash(r, _flash.get(c, 0.0))
		if spell and not player.online:
			for k in player.prog.ranks[i]:
				draw_rect(Rect2(r.position + Vector2(6 + k * 8, SLOT - 11), Vector2(6, 3)), GOLD)
			if player.prog.can_rank_up(i):
				_text(T.DISPLAY, r.position + Vector2(SLOT - 22, 22), "+", 18, T.LIME, HORIZONTAL_ALIGNMENT_CENTER, 16.0)
		_draw_cap(Vector2(r.get_center().x - _cap_width(hints[i], 13) / 2.0, r.end.y - 9.0), hints[i], 13, 22.0, 4.0)

	if player.camp_match:
		for c in cols.size():
			var rank: int = player.camp_levels[c]
			if rank == 0:
				continue
			var r := column_rect(c)
			var tint := GOLD if rank == 3 else T.FOAM
			if rank == 3:
				draw_rect(r, GOLD, false, 2)
			var pos := r.position + Vector2(3, 3)
			draw_rect(Rect2(pos, Vector2(28, 8)), T.INK)
			for level in 3:
				draw_rect(Rect2(pos + Vector2(2 + level * 8, 2), Vector2(7, 4)), tint if level < rank else T.SLATE2)

## Ready: a white ring that settles back to ink in three steps (the prototype's @keyframes ready).
func _draw_ready_flash(r: Rect2, left: float) -> void:
	if left <= 0.0:
		return
	var k := 1.0 - left / READY_FLASH
	var step := floorf(k * 3.0) / 3.0
	draw_rect(r, Color.WHITE.lerp(T.INK, step), false, 3.0)
	draw_rect(r.grow(4), Color(1, 1, 1, 1.0 - step), false, 4.0)

## An empty drop slot: a dim tile with a dash.
func _draw_empty(r: Rect2, color: Color) -> void:
	_draw_tile(r, true)
	_text(T.DISPLAY, Vector2(r.position.x, _mid(T.DISPLAY, r.position.y, r.size.y, 26)), "-", 26, Color(color, 0.6), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

## The passive tile: the deep slate, its icon a little dimmer, lit while its state is active.
func _draw_passive(r: Rect2) -> void:
	var h := player.hero
	if h.passive_name == "":
		_draw_empty(r, PASSIVE_COLOR)
		return
	_draw_tile(r, true)
	var lit := (h.steady_aim and player.charge_show > 0.0 and player.draw_rate() > 1.0) or player.passive_lit()   # Stalk faded, a wave ready, Fiendform...
	var icon := ArenaUi.passive_icon(h)
	if icon:
		_draw_icon(r, icon, 1.0 if lit else 0.8)
	else:
		var initials := ""
		for w in h.passive_name.split(" "):
			if w != "":
				initials += w[0]
		_text(T.DISPLAY, Vector2(r.position.x, _mid(T.DISPLAY, r.position.y, r.size.y, 24)), "67" if h.lives_67 else initials.to_upper(), 24, Color.WHITE if lit else PASSIVE_COLOR, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if lit:
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
		draw_rect(r.grow(-1.5), Color(PASSIVE_COLOR, 0.5 + 0.5 * pulse), false, 3.0)
	if h.steady_aim and lit:
		_text(T.DISPLAY, r.position + Vector2(0, SLOT - 8), "x2", 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if h.lives_67:   # 67 Lives and Tide Breaker have a wait: shown like a skill cooldown
		_draw_cooldown(r, player._lives_cd, Player.LIVES_CD)
	if h.tide_wave:
		_draw_cooldown(r, player._wave_cd, Player.WAVE_CD - 0.75 * player.camp_bonus(2))

## The held weapon covers the slot with its icon; a timed one also shows uses left and its lifetime bar.
func _draw_weapon(i: int, r: Rect2) -> void:
	var w: FsWeapon = player.weapons[i]
	var col := PvpPickup.tier_color(w.id)
	draw_rect(r.grow(-3), Color(PvpPickup.COLORS[w.id], 0.35))
	_text(T.DISPLAY, Vector2(r.position.x, _mid(T.DISPLAY, r.position.y, r.size.y - 6.0, 32)), PvpPickup.ICONS[w.id], 32, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if w.permanent():
		return
	_text(T.DISPLAY, r.position + Vector2(0, r.size.y - 8.0), "x%d " % w.uses, 14, Color(1, 0.95, 0.6), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4.0)
	var left := clampf(w.seconds_left() / w.time, 0.0, 1.0)
	draw_rect(Rect2(r.position + Vector2(0, -8), Vector2(r.size.x, 5)), Color(0, 0, 0, 0.8))
	draw_rect(Rect2(r.position + Vector2(0, -8), Vector2(r.size.x * left, 5)), col if left > 0.25 else ArenaUi.DANGER)

## The ultimate: the icon under rising pixel water (teal, gold when full), the charge in %, a gold ring that pulses when ready.
## The prototype's `.sl.ult::after`: a 11px-blurred vertical gradient (deep teal to light aqua, or amber to gold when full)
## sitting 3px outside the tile at u * 0.85 opacity. Built from stacked, gradient-filled rings that fade outwards.
func _ult_glow(r: Rect2, u: float, full: bool) -> void:
	if u <= 0.01:
		return
	var la := Color("#d99a2c") if full else Color("#0d5a70")
	var lb := Color("#ffd982") if full else Color("#8ff0e8")
	var steps := 9
	for k in steps:
		var g := 3.0 + k * 1.6
		var fall := pow(1.0 - float(k) / steps, 2.0)
		var a := u * 0.85 * 0.2 * fall
		var q := r.grow(g)
		var pts := PackedVector2Array([q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)])
		var cols := PackedColorArray([Color(lb, a), Color(lb, a), Color(la, a), Color(la, a)])
		draw_polygon(pts, cols)

func _draw_ult(r: Rect2) -> void:
	if player.spells.size() <= Player.ULT_SLOT or player.ult_slot_empty():
		_draw_empty(r, ArenaUi.ULT_COLOR)
		return
	var full := player.ult_ready()
	var u := _ul_v
	var pal: Array = PAL_FULL if full else PAL_ULT
	_ult_glow(r, u, full)
	_draw_tile(r)
	var icon := ArenaUi.ult_icon(player.hero)
	if icon:
		_draw_icon(r, icon)
	_liquid(u, full)
	if _ul_tex:
		draw_texture_rect(_ul_tex, Rect2(r.position + Vector2(3, 3), Vector2(64, 64)), false)
	var label := "READY" if full else "%d%%" % int(round(player.ult_fraction() * 100.0))
	var f := T.DISPLAY
	var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_text(f, Vector2(r.end.x - 5.0 - tw, r.position.y + 4.0 + f.get_ascent(14)), label, 14, T.CREAM)
	if full:
		var beat := int(Time.get_ticks_msec() / 500) % 2 == 1   # ulton: steps(2) every second
		draw_rect(r, T.CREAM if beat else T.GOLD_HI, false, 3.0)
		draw_rect(r.grow(6.0 if beat else 3.0), T.GOLD, false, 6.0 if beat else 3.0)

## Port of the prototype's ulDraw: a 32 x 32 dithered water column, redrawn about nine times a second.
func _liquid(lv: float, full: bool) -> void:
	var fr := int(Time.get_ticks_msec() / 110)
	if fr == _ul_fr and absf(lv - _ul_last_v) <= 0.002 and _ul_tex != null:
		return
	_ul_fr = fr
	_ul_last_v = lv
	if _ul_img == null:
		_ul_img = Image.create(32, 32, false, Image.FORMAT_RGBA8)
		_ul_tex = ImageTexture.create_from_image(_ul_img)
	_ul_img.fill(Color(0, 0, 0, 0))
	var pal: Array = PAL_FULL if full else PAL_ULT
	var foam: Color = Color("#ffe9a8") if full else Color("#c4faf2")
	var top: Color = Color("#fff4c8") if full else Color("#e8fffb")
	var t := fr * 0.55
	if lv > 0.004:
		var base := 32.0 - lv * 32.0
		for c in 32:
			var wv := roundi(1.7 * sin(c / 32.0 * TAU * 2.0 + t) + 0.9 * sin(c / 32.0 * TAU * 3.0 - t * 0.8))
			var sy := maxi(0, roundi(base + wv))
			for k in range(1, 4):
				if sy - k < 0:
					break
				if sy - k > 31:
					continue
				_ul_img.set_pixel(c, sy - k, Color(foam, 0.2 * (4 - k) / 1.5))
			for y in range(sy, 32):
				var tt := (31 - y) / 31.0 * 4.999
				var i := int(tt)
				if tt - i > BAYER[(y & 3) * 4 + (c & 3)] / 16.0:
					i = mini(4, i + 1)
				var col: Color = pal[i]
				if y == sy:
					col = top
				elif y == sy + 1 and (c + int(t * 2.0)) % 5 < 3:
					col = foam
				_ul_img.set_pixel(c, y, Color(col, 0.75))
			if (c * 7 + int(t * 1.5)) % 13 == 0 and sy + 2 < 32:
				_ul_img.set_pixel(c, sy + 1, Color(1, 1, 1, 0.75))
		for k in 3:
			var bx := (k * 11 + 5) % 32
			var by := 31 - ((int(t * 2.2) + k * 9) % maxi(2, roundi(lv * 32.0 - 2.0)))
			if by > base + 3.0:
				_ul_img.set_pixel(bx, by, Color(foam, 0.75))
	_ul_tex.update(_ul_img)

## Hovering a tile, the portrait or the dash opens the prototype's tooltip above it, centred and kept on screen.
func _draw_tooltip() -> void:
	var at := get_local_mouse_position()
	var parts := {}
	var anchor := Rect2()
	var c := column_at(at)
	if c >= 0:
		parts = tip_parts(columns()[c])
		anchor = column_rect(c)
	elif Rect2(PAD_L, PAD_T, PORT, PORT).has_point(at):
		parts = {"name": player.hero.display_name, "type": "Hero", "key": "", "text": "%d / %d HP" % [player.hp, player.max_hp], "meta": ""}
		anchor = Rect2(PAD_L, PAD_T, PORT, PORT)
	elif _dash_rect().has_point(at):
		parts = {"name": "Dash", "type": "Move", "key": HINTS_DASH[0 if player.online else player.player_index % 2],
			"text": "A quick burst in your move direction. Every hero has it; it is not a skill.",
			"meta": "%d charges, %.1f s to recharge each" % [Player.MAX_DASH, Player.DASH_RECHARGE]}
		if player.burdened():
			parts.name = "Royal Roar"
			parts.type = "Crown"
			parts.text = "Knock nearby enemies away after a short warning. Push them into water for a ring-out."
			parts.meta = "No damage  •  %.0fs cooldown" % Player.ROAR_CD
		anchor = _dash_rect()
	else:
		return
	var inner_w := TIP_W - 28.0
	var para_h := T.TEXT_500.get_multiline_string_size(parts.text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, 16).y * 1.3
	var h := 10.0 + 26.0 + 6.0 + para_h + 8.0 + (18.0 if parts.meta != "" else 0.0) + 14.0
	var vw := get_viewport_rect().size.x
	var screen_x := position.x + anchor.get_center().x * UI_SCALE
	draw_set_transform(Vector2(anchor.get_center().x, anchor.position.y), 0.0, Vector2.ONE / UI_SCALE)   # tooltip space: 1 unit = 1 screen px
	var box := Rect2(roundf(clampf(screen_x - TIP_W / 2.0, 10.0, vw - TIP_W - 10.0) - screen_x), -14.0 - h, TIP_W, h)
	CU.draw_plate(self, box, 1.0)
	var y := box.position.y + 10.0
	draw_string(T.DISPLAY, Vector2(box.position.x + 14.0, _mid(T.DISPLAY, y, 26.0, 20)), parts.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, T.CREAM)
	var nx := box.position.x + 14.0 + T.DISPLAY.get_string_size(parts.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 8.0
	if parts.key != "":
		_draw_cap(Vector2(nx, y + 2.0), parts.key, 12, 22.0, 4.0)
	var tw := T.TEXT_600.get_string_size(parts.type, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(T.TEXT_600, Vector2(box.end.x - 14.0 - tw, _mid(T.TEXT_600, y, 26.0, 13)), parts.type, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, T.MUTED)
	y += 32.0
	draw_multiline_string(T.TEXT_500, Vector2(box.position.x + 14.0, y + T.TEXT_500.get_ascent(16)), parts.text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, 16, -1, T.CREAM)
	if parts.meta != "":
		draw_string(T.TEXT_600, Vector2(box.position.x + 14.0, box.end.y - 14.0 - 4.0), parts.meta, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, T.GOLD_HI)

## Name, kind, key, text and the small gold line for a column.
func tip_parts(column: Variant) -> Dictionary:
	var parts := _base_tip(column)
	var slot: int = 2 if column is String else (3 if column == Player.ULT_SLOT else column)
	if player.camp_match and player.camp_levels[slot] == 3 and not (slot == 0 and player.weapon_active(0) and player.weapons[0].display_name == "Golden Bonk"):
		parts.text += "\nEvolution • " + Player.EVO.TEXT[player.camp_kit[slot]]
	return parts

func _base_tip(column: Variant) -> Dictionary:
	var slot: int = 2 if column is String else (3 if column == Player.ULT_SLOT else column)
	var key := "" if slot == 2 else ArenaUi.skill_key(slot, 0 if player.online else player.player_index)
	if slot < 2 and player.weapon_active(slot):
		var w: FsWeapon = player.weapons[slot]
		if player.camp_match and w.display_name != "Golden Bonk":
			return {"name": "%s   Lv %d" % [w.display_name, player.camp_levels[0]], "type": TYPES[slot], "key": key,
				"text": "%d damage per hit." % w.damage, "meta": "Attack interval %.2f s" % (w.cooldown * player.cooldown_mult * (1.0 - 0.075 * player.camp_bonus(0)))}
		return {"name": w.display_name, "type": TYPES[slot], "key": key, "text": "Your weapon: %d damage." % w.damage if w.permanent() else "Held weapon: %d uses left." % w.uses,
			"meta": "" if w.permanent() else "%d s left" % ceili(w.seconds_left())}
	var info := ArenaUi.skill_info(player.hero, slot)
	var meta: String = ["Cooldown %s s" % _num(player.cooldown_max[0]), "Cooldown %s s" % _num(player.cooldown_max[1]), "Always active", "Charges as you deal and take damage"][slot]
	var name: String = info[0]
	if slot == 1 and player.spells.size() > 1:
		name = player.spells[1].display_name
		meta = "Cooldown %s s" % _num(player.spells[1].cooldown * (1.0 - 0.08 * player.camp_bonus(1)))
	if player.camp_match and player.camp_levels[slot] > 0:
		name += "   Lv %d" % player.camp_levels[slot]
		if slot == 3:
			meta = "Requires %s charge" % _num(player.hero.ult_cost)
	return {"name": name, "type": TYPES[slot], "key": key, "text": info[1], "meta": meta}

func _num(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v

## Key, name and text of a column from columns(); a held weapon replaces the skill it covers.
func skill_detail(column: Variant) -> String:
	var p := tip_parts(column)
	return "%s  /  %s\n%s" % [p.key, p.name, p.text]
