class_name HeroPanel extends Control
## Combat HUD: one compact bar at the bottom centre. Portrait on the left; beside it the kit (LMB / RMB / passive / ult)
## over the health bar and the dash pips. Names and numbers live in the hover tooltip, not under the tiles.
## PvE also shows level, XP and gear. Hud.add_player creates one per player (two share the bottom edge).

const PAD := Vector2(6, 6)
const PORTRAIT := Rect2(0, 0, 58, 64)
const KIT_X := 66.0
const SLOT := 44.0
const PASSIVE_SLOT := 34.0         ## smaller than a skill: it has no button
const SLOT_GAP := 4.0
const HP_Y := 48.0
const HP_H := 13.0
const DASH_Y := 63.0
const DASH_H := 4.0
const CHIP := 24.0                 ## Draft Rounds: one owned item above the bar
const MARGIN := 6.0                ## px above the bottom edge
const PASSIVE_COLOR := ArenaUi.PASSIVE_COLOR
const ULT_COLOR := ArenaUi.ULT_COLOR
const GOLD := ArenaUi.GOLD
const TIP_WIDTH := 340.0
var player: Player
var side := 0                      ## 0 = centred (one player); -1 / 1 = left / right of centre (two on one screen)
var _portrait: Texture2D
var _gear_icons: Array[Texture2D] = []
var _shown := -1.0   ## HP the damage tail has drained down to
var _hooked := false

func _ready() -> void:
	var kit_end := column_rect(columns().size() - 1).end.x
	size = Vector2(kit_end, DASH_Y + DASH_H) + PAD * 2.0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for slot: String in Item.SLOTS:
		_gear_icons.append(ArenaUi.gear_icon(slot))

## Index into columns() of the skill tile under `at` (panel coordinates), -1 when there is none.
func column_at(at: Vector2) -> int:
	for c in columns().size():
		if column_rect(c).has_point(at - PAD):
			return c
	return -1

## Hovering a skill tile, build chip or portrait opens its details above the panel, centred on it and kept on screen (Godot's
## own tooltip opens at the cursor and runs off the bottom of the screen).
func _draw_tooltip() -> void:
	var at := get_local_mouse_position()
	var c := column_at(at)
	var text := ""
	var centre := 0.0
	if c >= 0:
		text = skill_detail(columns()[c])
		centre = column_rect(c).get_center().x
	elif PORTRAIT.has_point(at - PAD):
		text = "%s\n%d / %d HP" % [player.hero.display_name, player.hp, player.max_hp]
		if GameMode.is_rounds(Net.mode):
			text += "\nCrit chance %.0f%%  ·  Crit damage %.0f%%\nEvasion %.0f%%  ·  Move speed bonus %.0f%%" % [
				player.draft_crit_chance * 100.0, player.draft_crit_damage * 100.0, player.draft_evasion * 100.0,
				player.draft_movement_bonus() * 100.0]
		centre = PORTRAIT.get_center().x
	elif GameMode.is_rounds(Net.mode):
		var runes := Draft.runes(player.build)
		for i in Draft.MAX_RUNES + 1:
			var chip := _build_chip_rect(i)
			if chip.has_point(at - PAD) and (i < runes.size() or i == Draft.MAX_RUNES):
				var id: String = player.draft_relic if i == Draft.MAX_RUNES else runes[i]
				if id == "":
					text = "Relic\nDefeat your personal boss on round 10, 20, and every tenth round."
				else:
					text = "%s\n%s" % [Draft.title(id), Draft.describe(id)]
					if i == Draft.MAX_RUNES:
						text += "\n" + Draft.relic_rank_text(id, player.draft_relic_rank)
						if id == Draft.ECHO_SPUR and player.draft_echo_ready():
							text += "\nReady for RMB"
				centre = chip.get_center().x
				break
	if text == "":
		return
	var f := ArenaUi.BODY
	var width := TIP_WIDTH - 40.0
	var body := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, 16)
	var x := clampf(PAD.x + centre - TIP_WIDTH / 2.0, 8.0 - position.x, get_viewport_rect().size.x - position.x - TIP_WIDTH - 8.0)
	var height := maxf(body.y + 32.0, 64.0)   # the ornate frame needs 64
	var lift := CHIP + 47.0 if GameMode.is_rounds(Net.mode) else 6.0
	var box := Rect2(roundf(x), -height - lift, TIP_WIDTH, height)
	ArenaUi.panel(self, box)
	draw_multiline_string(f, box.position + Vector2(20, 16 + f.get_ascent(16)), text, HORIZONTAL_ALIGNMENT_LEFT, width, 16, -1, ArenaUi.INK)

## Key, name and text of a column from columns(); a held weapon replaces the skill it covers.
func skill_detail(column: Variant) -> String:
	var slot: int = 2 if column is String else (3 if column == Player.ULT_SLOT else column)
	if slot == 2 and GameMode.is_rounds(Net.mode):
		var passive := Draft.owned_of_kind(player.build, "p")
		if passive == "":
			return "Passive\nPick a passive from the Draft shop."
		return "Passive / %s\n%s" % [Draft.title(passive), Draft.describe(passive)]
	var key := ArenaUi.skill_key(slot, 0 if player.online else player.player_index)
	if slot < 2 and player.weapon_active(slot):
		var w: FsWeapon = player.weapons[slot]
		if w.permanent():
			var weapon_id := Draft.owned_of_kind(player.build, "w")
			var detail := "%s  /  %s\n%d damage · %.2fs cooldown" % [key, w.display_name, w.damage,
				w.cooldown * player.cooldown_mult * player.draft_slot_cooldown(0)]
			return detail + "\n" + Draft.growth_text(weapon_id) if Draft.has_catalogue_weapon(weapon_id) else detail
		return "%s  /  %s\nHeld weapon: %d uses left, %d s." % [key, w.display_name, w.uses, ceili(w.seconds_left())]
	var info := ArenaUi.skill_info(player.hero, slot)
	var text := "%s  /  %s\n%s" % [key, info[0], info[1]]
	if slot == 1 and player.spells.size() > 1:
		text = "%s  /  %s\n%s\nCooldown: %.1f s" % [key, player.spells[1].display_name, info[1], player.spells[1].cooldown]
	if GameMode.is_rounds(Net.mode):
		var draft_id := "s:" + player.hero.rmb_skill if slot == 1 else Draft.owned_of_kind(player.build, "u") if slot == 3 else ""
		if slot == 0:
			draft_id = Draft.owned_of_kind(player.build, "w")
			if draft_id.is_empty():
				draft_id = Draft.BONK
			text += "\nRank %d · %d damage · %.2fs cooldown" % [Draft.level_of(player.build, draft_id), player.spells[0].damage, player.spells[0].cooldown]
		if slot == 3 and draft_id != "":
			var ult := player.spell_in(Player.ULT_SLOT)
			if ult is Meteor:
				text += "\n" + Draft.meteor_preview(ult, player.hero.ult_cost, ult.cooldown)
			else:
				text += "\n%d charge required" % ceili(player.hero.ult_cost)
		if draft_id != "":
			text += "\n%s (through Lv %d)" % [Draft.growth_text(draft_id), Draft.GROWTH_CAP]
	return text

## A skill tile's box, in content coordinates (PAD inside the panel). Tiles sit on a shared baseline.
func column_rect(c: int) -> Rect2:
	var cols := columns()
	var x := KIT_X
	for i in c:
		x += _tile_size(cols[i]) + SLOT_GAP
	var side_px := _tile_size(cols[c])
	return Rect2(x, SLOT - side_px, side_px, side_px)

func _tile_size(column: Variant) -> float:
	return PASSIVE_SLOT if column is String else SLOT

func _process(delta: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	var x := (vp.x - size.x) / 2.0
	if side != 0:
		x = vp.x / 2.0 + (8.0 if side > 0 else -size.x - 8.0)
	position = Vector2(x, vp.y - size.y - MARGIN).round()
	if not is_instance_valid(player):
		return
	if not _hooked and player.prog != null:
		_hooked = true
		player.prog.leveled_up.connect(func(lv: int) -> void: LevelUpPicker.request(get_tree(), player, lv))
	if _shown < player.hp:
		_shown = player.hp
	else:
		_shown = move_toward(_shown, player.hp, player.max_hp * 0.5 * delta)
	queue_redraw()

func _text(pos: Vector2, s: String, px: int, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var f := ArenaUi.BODY
	draw_string_outline(f, pos, s, align, width, px, 4, ArenaUi.NIGHT)
	draw_string(f, pos, s, align, width, px, col)

func _draw() -> void:
	if not is_instance_valid(player) or player.prog == null:
		return
	ArenaUi.plate(self, Rect2(Vector2.ZERO, size), 0.82)
	draw_set_transform(PAD)
	_draw_portrait()
	_draw_skills()
	_draw_hp()
	_draw_dash()
	_draw_build()
	if not player.online:
		_draw_progression()
	draw_set_transform(Vector2.ZERO)
	_draw_tooltip()

func _draw_portrait() -> void:
	if _portrait == null:
		var color: String = Player.TEAM_SPRITES[player.team] if player.team >= 0 else Player.COLORS[player.player_index % Player.COLORS.size()]
		_portrait = ArenaUi.portrait(player.hero, color)
	var tint := Color(0.35, 0.35, 0.35) if player.down else Color.WHITE
	draw_rect(PORTRAIT, ArenaUi.NIGHT)
	draw_texture_rect(_portrait, Rect2(PORTRAIT.position + Vector2(0, 3), Vector2(58, 58)), false, tint)
	var edge: Color = Player.TEAM_COLORS[player.team] if player.team >= 0 else Player.NAME_COLORS[player.player_index % Player.NAME_COLORS.size()]
	draw_rect(PORTRAIT, edge, false, 2.0)

func _draw_progression() -> void:
	var need := player.prog.xp_to_next()
	var ratio := 1.0 if need == 0 else float(player.prog.xp) / need
	draw_rect(Rect2(0, PORTRAIT.end.y - 4.0, PORTRAIT.size.x * ratio, 3), Color("#8ecad1"))
	_text(Vector2(3, PORTRAIT.end.y - 6.0), "LV %d" % player.prog.level, 12, GOLD)
	for i in Item.SLOTS.size():
		var slot := Rect2(i * 20.0, -26.0, 18, 18)
		var item: Item = player.equipment.get(Item.SLOTS[i])
		draw_rect(slot, ArenaUi.NIGHT)
		draw_texture_rect(_gear_icons[i], slot.grow(-2), false, Color.WHITE if item else Color(1, 1, 1, 0.3))
		draw_rect(slot, item.color() if item else ArenaUi.EDGE, false, 1.0)
	if player.prog.skill_points > 0:
		_text(Vector2(64, -12), "Skill points: %d  [Tab]" % player.prog.skill_points, 14, ArenaUi.MOSS)

## Draft Rounds: rune and relic equipment sit above the combat kit.
func _draw_build() -> void:
	if not GameMode.is_rounds(Net.mode):
		return
	var ids := Draft.runes(player.build)
	var progress := Draft.rune_progress(player.build)
	for i in Draft.MAX_RUNES + 1:
		var relic := i == Draft.MAX_RUNES
		var id: String = player.draft_relic if relic else (ids[i] if i < ids.size() else "")
		var r := _build_chip_rect(i)
		var color := Draft.color(id) if id != "" else (ULT_COLOR if relic else ArenaUi.EDGE)
		draw_rect(r, Color(ArenaUi.NIGHT, 0.9))
		var families := Draft.rune_families(id) if id != "" and not relic else PackedStringArray()
		var active := relic
		if id == Draft.ECHO_SPUR:
			active = player.draft_echo_ready()
			if active:
				color = DraftMove.RelicPulse.ECHO_INK
		for family in families:
			active = active or int(progress.get(family, 0)) >= 2
		var symbol := "R" if relic else "-"
		if id != "":
			symbol = Draft.short_name(id) if relic else Draft.rune_mark(id)
		draw_rect(r.grow(-2), Color(color, 0.34 if active else 0.15))
		_text(r.position + Vector2(0, 16), symbol, 12, color, HORIZONTAL_ALIGNMENT_CENTER, CHIP)
		if families.size() == 2:
			var secondary: Color = Draft.FAMILY_COLORS[families[1]]
			draw_rect(Rect2(r.position + Vector2(3, CHIP - 5), Vector2(CHIP - 6, 2)), secondary)
		draw_rect(r, color, false, 2.0 if active and id != "" else 1.0)
	_text(_build_chip_rect(Draft.MAX_RUNES).position + Vector2(CHIP + 10, 16), "Lv %d" % player.draft_level, 15, GOLD)
	var x := 0.0
	var y := -CHIP - PAD.y - 7.0
	for family: String in Draft.COMBOS:
		var count: int = progress.get(family, 0)
		if count > 0:
			var text := "%s %d/4" % [family, count]
			var tint: Color = Draft.FAMILY_COLORS[family]
			var width := ArenaUi.BODY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10.0
			if x > 0.0 and x + width > 310.0:
				x = 0.0
				y -= 16.0
			_text(Vector2(x, y), text, 14, tint if count >= 2 else tint.darkened(0.22))
			x += width

func _build_chip_rect(index: int) -> Rect2:
	return Rect2(index * (CHIP + 2.0) + (6.0 if index == Draft.MAX_RUNES else 0.0), -CHIP - PAD.y - 2.0, CHIP, CHIP)

func _draw_hp() -> void:
	var bar := Rect2(KIT_X, HP_Y, size.x - PAD.x * 2.0 - KIT_X, HP_H)
	var ratio := clampf(float(player.hp) / player.max_hp, 0.0, 1.0)
	draw_rect(bar.grow(1), Color.BLACK)
	draw_rect(bar, ArenaUi.NIGHT)
	var tail := clampf(_shown / player.max_hp, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * tail), bar.size.y)), GOLD)
	var color := Color("#4f9e3c") if ratio > 0.5 else (Color("#b8862f") if ratio > 0.25 else ArenaUi.DANGER)
	draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * ratio), bar.size.y)), color)
	if player.shield_hp > 0 and player.buffed("shield"):
		var shield := clampf(float(player.shield_hp) / player.max_hp, 0.0, 1.0)
		draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * shield), 4)), Color(0.92, 0.96, 1.0))
	var text := "DOWN" if player.down else "%d / %d" % [player.hp, player.max_hp]
	_text(bar.position + Vector2(0, 11), text, 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x)

## One segment per dash; the next one fills while it recharges.
func _draw_dash() -> void:
	var width := size.x - PAD.x * 2.0 - KIT_X
	var seg := (width - (Player.MAX_DASH - 1) * SLOT_GAP) / Player.MAX_DASH
	for i in Player.MAX_DASH:
		var r := Rect2(KIT_X + i * (seg + SLOT_GAP), DASH_Y, seg, DASH_H)
		draw_rect(r, ArenaUi.NIGHT)
		var fill := 1.0 if i < player.dash_charges else 0.0
		if i == player.dash_charges:
			fill = clampf(1.0 - player.dash_recharge / player.dash_recharge_time(), 0.0, 1.0)
		draw_rect(Rect2(r.position, Vector2(seg * fill, DASH_H)), Color("#8ecad1") if i < player.dash_charges else Color("#4a6a80"))

## The kit as the player knows it: LMB, RMB, PASSIVE (no button), ULT. Column -> what it shows.
func columns() -> Array:
	var out: Array = [0, 1]
	if player.hero.passive_name != "" or _drop_kit():
		out.append("passive")
	if player.spells.size() > Player.ULT_SLOT or _drop_kit():
		out.append(Player.ULT_SLOT)
	return out

## Bonker shows empty passive and ult slots until equipped.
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

func _draw_cooldown(r: Rect2, left: float, total: float) -> void:
	if left <= 0.0:
		return
	var frac := clampf(left / maxf(total, 0.01), 0.0, 1.0)
	var shade := Color(0, 0, 0, 0.68)
	if frac >= 0.995:
		draw_rect(r, shade)
	elif frac > 0.01:
		draw_colored_polygon(sweep_points(r, frac), shade)
	if total >= 1.0:   # fast basics sweep without a number
		_text(r.position + Vector2(0, r.size.y / 2.0 + 7.0), str(ceili(left)) if left >= 1.0 else "%.1f" % left, 20,
			Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

## The button, in the tile's top-left corner.
func _draw_key(r: Rect2, key: String) -> void:
	var w := ArenaUi.BODY.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 4.0
	draw_rect(Rect2(r.position, Vector2(w, 12)), Color(0, 0, 0, 0.75))
	draw_string(ArenaUi.BODY, r.position + Vector2(2, 10), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ArenaUi.SUN)

func _draw_skills() -> void:
	var hints: Array = Hud.HINTS[0 if player.online else player.player_index % 2]
	var cols := columns()
	for c in cols.size():
		var r := column_rect(c)
		draw_rect(r, ArenaUi.SHADE)
		if cols[c] is String:
			_draw_passive(r)
			continue
		var i: int = cols[c]
		if i == Player.ULT_SLOT:
			_draw_ult(r)
			_draw_key(r, hints[i])
			continue
		var spell: Spell = player.spells[i] if i < player.spells.size() else null
		if player.weapon_active(i):
			_draw_weapon(i, r)
		elif spell:
			var tint := Color.WHITE
			if i == 1 and player.hero.rmb_skill == "strike_bolt":
				tint = Color("#ffe3a3")
			elif i == 1 and player.hero.rmb_skill == "storm_bolt":
				tint = Color("#8de5ff")
			elif i == 1 and spell is EmberField:
				tint = spell.tint
			if spell is DraftMove:
				_draw_draft_skill_mark(r, "s:" + spell.move_id, spell.tint)
			elif i == 0 and player.build.has(Draft.ROUNDHOUSE):
				_draw_draft_skill_mark(r, Draft.ROUNDHOUSE, Draft.color(Draft.ROUNDHOUSE))
			else:
				draw_texture_rect(ArenaUi.skill_icon(player.hero, i), r.grow(-4), false, tint)
		_draw_cooldown(r, player.cooldowns[i], player.cooldown_max[i])
		draw_rect(r, ArenaUi.EDGE, false, 2.0)
		if spell and not player.online:
			for k in player.prog.ranks[i]:
				draw_rect(Rect2(r.position + Vector2(3 + k * 8, SLOT - 6), Vector2(6, 3)), GOLD)
			if player.prog.can_rank_up(i):
				_text(r.position + Vector2(SLOT - 16, 14), "+", 16, ArenaUi.MOSS, HORIZONTAL_ALIGNMENT_CENTER, 16.0)
		_draw_key(r, hints[i])

## An empty drop slot: a dim tile with a dash.
func _draw_empty(r: Rect2, color: Color) -> void:
	draw_rect(r, Color(color, 0.06))
	_text(r.position + Vector2(0, r.size.y / 2.0 + 6.0), "-", 20, Color(color, 0.5), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	draw_rect(r, Color(color, 0.3), false, 1.0)

## The ult charge fills from the bottom, with the ability icon and a pulse when ready.
func _draw_ult(r: Rect2) -> void:
	if player.spells.size() <= Player.ULT_SLOT or player.ult_slot_empty():
		_draw_empty(r, ULT_COLOR)
		return
	var frac := player.ult_fraction()
	var spell := player.spells[Player.ULT_SLOT]
	var storm: bool = spell is Meteor and spell.drops > 1
	var cooldown := player.cooldowns[Player.ULT_SLOT] if storm else 0.0
	var full := player.ult_ready() and cooldown <= 0.0
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
	var fill := roundf(r.size.y * frac)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - fill), Vector2(r.size.x, fill)), Color(ULT_COLOR, 0.85 if full else 0.45))
	var icon := ArenaUi.ult_icon(player.hero)
	if spell is DraftMove:
		_draw_draft_skill_mark(r, "u:" + spell.move_id, spell.tint)
	elif storm:
		_draw_draft_skill_mark(r, Draft.METEOR_STORM, Meteor.FIRE.lightened(0.3))
	elif icon:
		draw_texture_rect(icon, r.grow(-4), false, Color.WHITE if full else Color(0.55, 0.55, 0.6))
	var label := ("" if icon or spell is DraftMove or storm else "ULT") if full else "%d%%" % int(frac * 100.0)
	if cooldown > 0.0:
		_draw_cooldown(r, cooldown, player.cooldown_max[Player.ULT_SLOT])
		label = "%.1fs" % cooldown
	_text(r.position + Vector2(0, r.size.y - 5.0), label, 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if full:
		draw_rect(r.grow(1), Color(GOLD, 0.6 + 0.4 * pulse), false, 3.0)
	else:
		draw_rect(r, Color(ULT_COLOR, 0.5), false, 2.0)

func _draw_draft_skill_mark(r: Rect2, id: String, color: Color) -> void:
	draw_rect(r.grow(-4), Color(color, 0.13))
	_text(r.position + Vector2(0, r.size.y * 0.5 + 3.0), Draft.short_name(id), 15, color, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

## The passive tile uses dedicated art or initials, and lights up when its active state can be shown.
func _draw_passive(r: Rect2) -> void:
	var h := player.hero
	var draft := GameMode.is_rounds(Net.mode)
	if h.passive_name == "":
		if draft:
			draw_rect(r, Color(PASSIVE_COLOR, 0.08))
			draw_rect(r, Color(PASSIVE_COLOR, 0.5), false, 1.0)
			_text(r.position + Vector2(0, r.size.y / 2.0 + 5.0), "P", 14, PASSIVE_COLOR, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			return
		_draw_empty(r, PASSIVE_COLOR)
		return
	var lit := (h.steady_aim and player.charge_show > 0.0 and player.draw_rate() > 1.0) or player.passive_lit()   # Stalk faded, a wave ready, Fiendform...
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
	draw_rect(r, Color(PASSIVE_COLOR, 0.35 + 0.35 * pulse) if lit else Color(PASSIVE_COLOR, 0.12))
	var icon: Texture2D = null if draft else ArenaUi.passive_icon(h)
	var baseline := r.position + Vector2(0, r.size.y / 2.0 + 7.0)
	if icon:
		draw_texture_rect(icon, r.grow(-3), false)
	else:
		var initials := ""
		for w in h.passive_name.split(" "):
			if w != "":
				initials += w[0]
		_text(baseline, "67" if h.lives_67 else initials.to_upper(), 16, Color.WHITE if lit else PASSIVE_COLOR, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if lit and h.steady_aim:
		_text(r.position + Vector2(0, r.size.y - 3.0), "x2", 12, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if h.lives_67:   # 67 Lives and Tide Breaker have a wait: shown like a skill cooldown
		_draw_cooldown(r, player._lives_cd, Player.LIVES_CD)
	if h.tide_wave:
		_draw_cooldown(r, player._wave_cd, Player.WAVE_CD)
	draw_rect(r, Color(PASSIVE_COLOR, 0.6 + 0.4 * pulse) if lit else Color(PASSIVE_COLOR, 0.6), false, 1.0)

## The held weapon covers the slot with its icon; a timed one also shows uses left and its lifetime bar.
func _draw_weapon(i: int, r: Rect2) -> void:
	var w: FsWeapon = player.weapons[i]
	var col := PvpPickup.tier_color(w.id)
	draw_rect(r.grow(-3), Color(PvpPickup.COLORS[w.id], 0.35))
	_text(r.position + Vector2(0, 28), PvpPickup.ICONS[w.id], 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if w.permanent():
		return
	_text(r.position + Vector2(0, r.size.y - 3.0), "x%d " % w.uses, 12, Color(1, 0.95, 0.6), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
	var left := clampf(w.seconds_left() / w.time, 0.0, 1.0)
	draw_rect(Rect2(r.position + Vector2(0, -6), Vector2(r.size.x, 4)), Color(0, 0, 0, 0.8))
	draw_rect(Rect2(r.position + Vector2(0, -6), Vector2(r.size.x * left, 4)), col if left > 0.25 else ArenaUi.DANGER)
