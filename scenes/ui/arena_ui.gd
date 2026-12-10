class_name ArenaUi extends RefCounted

static var THEME: Theme = ChitaTheme.build()
const BODY := preload("res://assets/ui/fira_ui.tres")   ## UI font test (Fira Sans Condensed); alagard_ui.tres is the original
const DISPLAY := BODY
const SHEET := preload("res://assets/ui/ornate/charcoal_sheet.png")
const BACKDROP := preload("res://assets/ui/arena-diorama.png")
const ABILITIES := preload("res://assets/ui/ability-icons.png")
const EQUIPMENT := preload("res://assets/ui/equipment-icons.png")
const PORTRAITS := preload("res://assets/ui/fighter-sprites.png")
const HERO_SKILLS := {
	"knight": preload("res://assets/isometric_projecttile/Spells/Knight/SkillIcons.png"),
	"rogue": preload("res://assets/isometric_projecttile/Spells/Rogue/SkillIcons.png"),
	"paladin": preload("res://assets/isometric_projecttile/Spells/Paladin/SkillIcons.png"),
	"chaoslord": preload("res://assets/isometric_projecttile/Spells/ChaosLord/SkillIcons.png"),
}
const CROWN := preload("res://assets/ui/crown.png")
const SWORDS := preload("res://assets/ui/crossed-swords.png")
# A charcoal ramp (the sheet's) plus bone text. Colour is kept for what means something in a fight:
# GOLD is reward (crown, level, money), MOSS ready, DANGER danger; the world and the heroes supply the rest.
const INK := Color("#f1ead0")
const MUTED := Color("#9fb2ba")
const SHADE := Color("#1a2c3a")
const SLATE := Color("#233a4c")
const EDGE := Color("#0b141b")
const NIGHT := Color("#081820")
const SUN := Color("#ffffff")   ## headings and the current selection
const GOLD := Color("#f0b545")
const MOSS := Color("#9fdc6f")
const DANGER := Color("#ff6a4d")

# Pieces of the sheet. Left and right arrows: the outlined pair reads on both the dark and the lit button.
const ARROWS := [Rect2(394, 46, 20, 16), Rect2(362, 46, 20, 16)]
const SCROLL := Rect2(340, 145, 17, 17)   ## flanks a title
const WAVE := Rect2(293, 183, 46, 15)     ## under a title
const CROWNLET := Rect2(262, 150, 28, 12) ## bottom centre of a panel ...
const SPRIG := Rect2(260, 168, 16, 10)    ## ... with one of these each side
const CORNER := Rect2(340, 171, 29, 27)   ## bottom-left corner of a panel (mirrored on the right)

# Atlas order matches the numbered isometric character folders.
const PORTRAIT_CELLS := {
	"1Knight": 0, "2Archer": 1, "3Wizard": 2, "4Paladin": 3, "5CamoArcher": 4,
	"6Mage": 5, "7DeathKnight": 6, "8DarkLord": 7, "9Longbow": 8, "10ChaosLord": 9, "11Rogue": 10,
	"12Nomad": 11, "13Berserker": 12, "14Barbarian": 13, "15Witchdoctor": 14, "16BowMan": 15, "17BarbArcher": 16,
	"18DarkKnight": 17, "19UndeadBerserker": 18, "20Warrior": 19, "21DarkArcher": 20, "22Necromancer": 21,
}
const SKILL_COLUMNS := 5
const SKILL_COLUMNS_BY_HERO := {"knight": 0, "rogue": 1, "wizard": 2, "ranger": 3, "bonker": 4}

static var _skills: Dictionary[String, Texture2D] = {}
static var _faded: StyleBoxFlat

static func backdrop(root: Control, veil := 0.0) -> void:
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var background := ColorRect.new()
	background.color = NIGHT
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)
	var art := picture(BACKDROP, Vector2.ZERO)
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	art.offset_left = -640
	art.offset_top = -360
	art.offset_right = 640
	art.offset_bottom = 360
	root.add_child(art)
	if veil > 0.0:
		scrim(root, veil)

static func scrim(root: Control, opacity: float) -> void:
	var shade := ColorRect.new()
	shade.color = Color(NIGHT, opacity)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)

static func picture(texture: Texture2D, extent: Vector2) -> TextureRect:
	var art := TextureRect.new()
	art.texture = texture
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.custom_minimum_size = extent
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art

static func heading(text: String, px: int) -> Label:
	var node := label(text, px, SUN)
	node.theme_type_variation = &"DisplayLabel"
	return node

static func label(text: String, px: int = 20, shade := INK) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", px)
	node.add_theme_color_override("font_color", shade)
	return node

static func button(text: String, action: Callable, primary := false) -> Button:
	var node := ChitaButton.new()
	node.text = text
	node.custom_minimum_size.y = 42
	if primary:
		node.theme_type_variation = &"PrimaryButton"
	if action.is_valid():
		node.pressed.connect(action)
	return node

## A screen's title: a pill with a flourish at each end and, with `wave`, one under it.
static func title(text: String, px := 32, wave := true) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -2)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", -6)
	var pill := label(text, px, SUN)
	pill.theme_type_variation = &"TitlePill"
	pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.custom_minimum_size.x = 220   # a short title still gets a pill, not a square
	pill.z_index = 1
	for side in 2:
		var flourish := flourish_art(SCROLL, side == 1)
		flourish.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(flourish)
		if side == 0:
			row.add_child(pill)
	box.add_child(row)
	if wave:
		box.add_child(flourish_art(WAVE))
	return box

## One of the sheet's flourishes as a centred picture, twice its size.
static func flourish_art(region: Rect2, mirrored := false) -> TextureRect:
	var atlas := AtlasTexture.new()
	atlas.atlas = SHEET
	atlas.region = region
	var art := picture(atlas, region.size * 2.0)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art.flip_h = mirrored
	return art

## Draws a flourish centred on `at`, `k` times its size.
static func draw_flourish(canvas: CanvasItem, region: Rect2, at: Vector2, k := 2.0, mirrored := false) -> void:
	var extent := region.size * k
	var box := Rect2((at - extent / 2.0).round(), extent)
	if mirrored:
		box.size.x = -extent.x
	canvas.draw_texture_rect_region(SHEET, box, region)

## The ornate frame, for HUD boxes at least 64 px high.
static func panel(canvas: CanvasItem, box: Rect2) -> void:
	canvas.draw_style_box(THEME.get_stylebox("panel", "Panel"), box)

## A button-shaped frame for HUD tiles: `kind` is a theme type ("Button" thick, "SmallButton" thin).
static func frame(canvas: CanvasItem, box: Rect2, kind := &"SmallButton") -> void:
	canvas.draw_style_box(THEME.get_stylebox("normal", kind), box)

## The dark, grey-edged plate behind the HUD's text boxes (clock, feed, cards), faded by `alpha`.
static func plate(canvas: CanvasItem, box: Rect2, alpha := 1.0) -> void:
	var style := THEME.get_stylebox("panel", "HudPlate") as StyleBoxFlat
	if alpha < 1.0:
		if not _faded:
			_faded = style.duplicate() as StyleBoxFlat
		_faded.bg_color = Color(style.bg_color, style.bg_color.a * alpha)   # read when the box is drawn: one copy serves all
		_faded.border_color = Color(style.border_color, alpha)
		style = _faded
	canvas.draw_style_box(style, box)

## The title pill, for HUD headings.
static func pill(canvas: CanvasItem, box: Rect2) -> void:
	canvas.draw_style_box(THEME.get_stylebox("normal", "TitlePill"), box)

## "Back" on a menu screen: Esc, or B on a gamepad. B is not in ui_cancel because in game it casts a skill.
static func back_pressed(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B)

static func defer_focus(target: Control) -> void:
	var select := func() -> void:
		if is_instance_valid(target) and target.is_inside_tree() and target.is_visible_in_tree():
			if not target is BaseButton or not target.disabled:
				target.grab_focus()
	select.call_deferred()

static func focusable(node: Control) -> Array[Control]:
	var items: Array[Control] = []
	for child in node.get_children():
		if child is Control and child.visible:
			if child.focus_mode == Control.FOCUS_ALL and (not child is BaseButton or not child.disabled):
				items.append(child)
			items.append_array(focusable(child))
	return items

## A pick-screen picture: the hero's sprite, whole, in the largest square the slot holds. Heroes that share a sprite set
## are told apart by their tint.
static func draw_selection_portrait(canvas: CanvasItem, hero: Hero, texture: Texture2D, rect: Rect2) -> void:
	var side := minf(rect.size.x, rect.size.y)
	var square := Rect2((rect.get_center() - Vector2(side, side) / 2.0).round(), Vector2(side, side))
	var tint := hero.tint.lerp(Color.WHITE, 0.4) if hero.base_id != "" else Color.WHITE
	canvas.draw_texture_rect(texture, square, false, tint)

static func portrait(hero: Hero, color: String) -> Texture2D:
	var variant := maxi(Hero.COLOR_ORDER.find(color), 0) % hero.units.size()
	return _atlas_cell(PORTRAITS, PORTRAIT_CELLS.get(hero.units[variant], 0), 3)

static func has_kit_art(hero: Hero) -> bool:
	return HERO_SKILLS.has(hero.id)

static func passive_icon(hero: Hero) -> Texture2D:
	return skill_icon(hero, 2) if has_kit_art(hero) else null

static func ult_icon(hero: Hero) -> Texture2D:
	var from := _art_hero(hero, 3)
	return skill_icon(from, 3) if has_kit_art(from) else null

## Whose art a slot shows: a skill or ult the Bonker borrowed (drops, Draft Rounds) wears its owner's icon.
static func _art_hero(hero: Hero, slot: int) -> Hero:
	if hero.id != "bonker" or slot not in [1, 3]:
		return hero
	var from := Hero.owner_of(hero.rmb_skill if slot == 1 else hero.ult_skill)
	return from if from else hero

static func skill_icon(hero: Hero, slot: int) -> Texture2D:
	hero = _art_hero(hero, slot)
	var art: Texture2D = HERO_SKILLS.get(hero.id, ABILITIES)
	var columns := 1 if art != ABILITIES else SKILL_COLUMNS
	var column: int = SKILL_COLUMNS_BY_HERO.get(hero.base_id if hero.base_id != "" else hero.id, 0)   # a placeholder borrows its base's icons
	var cell := column + slot * columns if art == ABILITIES else slot
	var key := "%s:%d" % [art.resource_path, cell]
	if not _skills.has(key):
		_skills[key] = _atlas_cell(art, cell, columns)
	return _skills[key]

static func gear_icon(slot: String) -> Texture2D:
	var cell: int = {"weapon": 1, "armor": 2, "trinket": 3}[slot]
	return _atlas_cell(EQUIPMENT, cell, 2)

static func _atlas_cell(texture: Texture2D, cell: int, columns: int) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	@warning_ignore("integer_division")
	var side := texture.get_width() / columns
	@warning_ignore("integer_division")
	atlas.region = Rect2((cell % columns) * side, (cell / columns) * side, side, side)
	atlas.filter_clip = true
	return atlas

# Kit slots on the pick screens: 0 basic (LMB), 1 signature skill (RMB), 2 passive, 3 ult (F).
const SKILL_SLOTS := 4
const PASSIVE_COLOR := Color(0.95, 0.8, 0.4)
const ULT_COLOR := Color(0.75, 0.4, 1.0)

static func skill_color(slot: int) -> Color:
	return [INK, SUN, PASSIVE_COLOR, ULT_COLOR][slot]

## Key hint under a kit slot: P1 keyboard+mouse, P2 gamepad (Hud.HINTS), the passive has no key.
static func skill_key(slot: int, player_index: int) -> String:
	if slot == 2:
		return "PASSIVE"
	return Hud.HINTS[player_index % 2][slot if slot < 2 else 2]

## [name, one-line text] of kit slot `slot` for the pick screens.
static func skill_info(hero: Hero, slot: int) -> Array[String]:
	if slot == 0:
		var kind := "Melee" if hero.attack_type == "melee" else ("Mid range" if hero.attack_range < 500.0 else "Long range")
		var text := "%s basic attack: %d damage, %d reach." % [kind, hero.basic_damage, int(hero.attack_range)]
		if hero.combo:
			text += " The third cast in a row is a finisher."
		return [hero.basic_name, text]
	if slot == 1:
		return [Hero.make_skill(hero.rmb_skill).display_name, hero.rmb_text]
	if slot == 2:
		if hero.passive_name == "":
			return ["No passive", "This hero has no passive."]
		return [hero.passive_name, hero.passive_text]
	if hero.ult_skill == "":
		return ["No ult yet", "This hero has no ult."]
	return [Hero.make_skill(hero.ult_skill).display_name, hero.ult_text]

## Draws a kit tile, with initials for passives without dedicated artwork.
static func draw_skill(canvas: CanvasItem, hero: Hero, slot: int, r: Rect2) -> void:
	var font := BODY
	canvas.draw_rect(r, SHADE)
	match slot:
		0, 1:
			canvas.draw_texture_rect(skill_icon(hero, slot), r.grow(-r.size.x / 6.0), false)
		2:
			canvas.draw_rect(r.grow(-4.0), Color(PASSIVE_COLOR, 0.15))
			var icon := passive_icon(hero)
			if icon:
				canvas.draw_texture_rect(icon, r.grow(-r.size.x / 6.0), false)
			else:
				var initials := ""
				for w in hero.passive_name.split(" "):
					if w != "":
						initials += w[0]
				canvas.draw_string(font, r.position + Vector2(0, r.size.y * 0.5 + 7), initials.to_upper() if initials != "" else "-",
					HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, PASSIVE_COLOR)
		3:
			canvas.draw_rect(r.grow(-4.0), Color(ULT_COLOR, 0.25))
			var icon := ult_icon(hero)
			if icon:
				canvas.draw_texture_rect(icon, r.grow(-r.size.x / 6.0), false)
			else:
				canvas.draw_string(font, r.position + Vector2(0, r.size.y * 0.5 + 6), "ULT" if hero.ult_skill != "" else "-",
					HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, ULT_COLOR)
	canvas.draw_rect(r, EDGE, false, 2.0)

## The ornate menu panel. `corners` adds the flourishes along its bottom edge (and the room they need); without them
## only the small centre one is drawn.
class OrnatePanel extends PanelContainer:
	var corners := true:
		set(value):
			corners = value
			_pad()

	func _init(with_corners := true) -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		corners = with_corners

	## Content margin under the last row, so it clears the flourishes.
	func _pad() -> void:
		var style := ArenaUi.THEME.get_stylebox("panel", "PanelContainer").duplicate() as StyleBox
		style.content_margin_bottom = 58.0 if corners else 36.0
		add_theme_stylebox_override("panel", style)
		queue_redraw()

	func _draw() -> void:
		if not has_theme_stylebox_override("panel") or not get_theme_stylebox("panel") is StyleBoxTexture:
			return
		var y := size.y - (30.0 if corners else 22.0)
		var middle := roundf(size.x / 2.0)
		ArenaUi.draw_flourish(self, ArenaUi.CROWNLET, Vector2(middle, y))
		if corners:
			ArenaUi.draw_flourish(self, ArenaUi.SPRIG, Vector2(middle - 44.0, y), 2.0, true)
			ArenaUi.draw_flourish(self, ArenaUi.SPRIG, Vector2(middle + 44.0, y))
			var corner := Vector2(16.0, size.y - 16.0) + Vector2(ArenaUi.CORNER.size.x, -ArenaUi.CORNER.size.y)
			ArenaUi.draw_flourish(self, ArenaUi.CORNER, corner)
			ArenaUi.draw_flourish(self, ArenaUi.CORNER, Vector2(size.x - corner.x, corner.y), 2.0, true)

## Controller-style hints: each key in a little keycap, then one word. pairs: [[key, word], ...]; key "arrows" draws
## up / down arrows.
static func key_hints(pairs: Array, px := 16) -> Control:
	var c := KeyHints.new()
	c.pairs = pairs
	c.px = px
	return c

class KeyHints extends Control:
	var pairs: Array = []
	var px := 16

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		var w := 0.0
		for pr: Array in pairs:
			w += _cap_w(pr[0]) + 8.0 + BODY.get_string_size(pr[1], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 24.0
		custom_minimum_size = Vector2(w, px + 10.0)

	func _cap_w(key: String) -> float:
		return 30.0 if key == "arrows" else maxf(BODY.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, px - 2).x + 12.0, 24.0)

	func _draw() -> void:
		var x := 0.0
		var h := px + 8.0
		var y0 := (size.y - h) / 2.0
		for pr: Array in pairs:
			var cw := _cap_w(pr[0])
			var cap := Rect2(Vector2(x, y0), Vector2(cw, h))
			draw_rect(Rect2(cap.position + Vector2(0, 2), cap.size), Color(0, 0, 0, 0.6))   # the key's lip
			draw_rect(cap, Color(INK, 0.16))
			draw_rect(cap, Color(INK, 0.6), false, 1.5)
			if pr[0] == "arrows":
				var m := cap.get_center()
				draw_colored_polygon(PackedVector2Array([m + Vector2(-9, 3), m + Vector2(-5, -4), m + Vector2(-1, 3)]), INK)
				draw_colored_polygon(PackedVector2Array([m + Vector2(1, -3), m + Vector2(9, -3), m + Vector2(5, 4)]), INK)
			else:
				draw_string(BODY, Vector2(x, y0 + h - 7), pr[0], HORIZONTAL_ALIGNMENT_CENTER, cw, px - 2, INK)
			x += cw + 8.0
			draw_string(BODY, Vector2(x, y0 + h - 6), pr[1], HORIZONTAL_ALIGNMENT_LEFT, -1, px, MUTED)
			x += BODY.get_string_size(pr[1], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 24.0
