extends Control
## Gym, solo-match and online hero selection, styled after the prototype's #heroes screen.
## The host starts the battle when everyone is ready or time runs out.

const CU := preload("res://scripts/ui/chita_ui.gd")
const T := preload("res://scripts/ui/chita_theme.gd")

const PICK_TIME := 30.0
const BIG_PX := 600.0          ## on-screen height of the big hero's sprite sheet frame

var _online := false
var _solo_match := false
var _has_roster := false
var _locked := false
var _time_left := PICK_TIME

var _stage: Control
var _bg: Control
var _glow: TextureRect
var _glow_grad: Gradient
var _rays: Rays
var _ring: TimerRing
var _tiles_box: GridContainer
var _tile_group: ButtonGroup
var _tiles: Array[Tile] = []
var _big_box: Control
var _big: AnimatedSprite2D
var _big_dirs: Array[SpriteFrames] = []
var _name_label: Label
var _chip_label: Label
var _chip_panel: PanelContainer
var _chip_style: StyleBoxFlat
var _description: Label
var _stats: Stats
var _skill_btns: Array[SkillBtn] = []
var _demo_head: StyleBoxFlat
var _demo_name: Label
var _demo_key: Label
var _demo_text: Label
var _pv: SubViewport                 ## the real game, in a window: a gym room with the hero casting on dummies
var _pv_map: WorldMap
var _pv_cam: Camera2D
var _pv_player: Player
var _pv_brain: PreviewBrain
var _pv_dummies: Array[Dummy] = []
var _view: TextureRect
var _clips := {}                     ## skill slot -> Array[Texture2D]: recorded takes of the current hero
var _rec: Array[Texture2D] = []      ## the take being recorded
var _pv_base := {}                   ## the room's own nodes (ground, walls): everything else is cleared between takes
var _take_len := 3.0
var _rec_slot := -1                  ## slot being recorded, -1 = none
var _rec_t := 0.0
var _rec_next := 0.0
var _play_t := 0.0
var _clip: Array[Texture2D] = []     ## the clip playing in the preview
const TAKES := [4.0, 4.8, 4.0, 5.4]    ## seconds per take, by kit slot (skills with lingering fields / delayed hits get longer)
const CLIP_FPS := 24.0
const CLIP_SIZE := Vector2i(516, 225)
var _demo_bar: ColorRect
var _stamp: PanelContainer
var _party: HBoxContainer
var _status: Label
var _lock_btn: ChitaButton
var _back_btn: ChitaButton

var _hero: Hero
var _skill := 0
var _konami := 0           ## how far into the Konami code the last presses got

const KONAMI_KEYS := [KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFT, KEY_RIGHT, KEY_B, KEY_A]
const KONAMI_PAD := [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT,
	JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_B, JOY_BUTTON_A]

const SEVEN_CODE := "67"   ## Six Seven
var _typed := ""           ## the last few characters typed here

## Secret codes on this screen, each unlocking a hero on this machine for good:
##  - the Konami code (arrows + B A, or the d-pad + B A): Pactknight
##  - typing "67": Six Seven
func _input(event: InputEvent) -> void:
	if _has_roster and Net.mode == GameMode.CROWN:
		return
	if ChatBox.typing:
		return
	if not PlaySettings.seven_unlocked and event is InputEventKey and event.pressed and not event.echo and event.unicode > 0:
		_typed = (_typed + char(event.unicode).to_lower()).right(SEVEN_CODE.length())
		if _typed == SEVEN_CODE:
			_typed = ""
			PlaySettings.seven_unlocked = true
			_unlock(Hero.six_seven())
			return
	if PlaySettings.pact_unlocked:
		return
	var code := -1   # this press, in the sequence's own terms; -1 = not a press we read
	var want: int
	if event is InputEventKey and event.pressed and not event.echo:
		code = event.keycode
		want = KONAMI_KEYS[_konami]
	elif event is InputEventJoypadButton and event.pressed:
		code = event.button_index
		want = KONAMI_PAD[_konami]
	if code == -1:
		return
	if code != want:
		var first: int = KONAMI_KEYS[0] if event is InputEventKey else KONAMI_PAD[0]
		_konami = 1 if code == first else 0
		return
	_konami += 1
	# the code's closing B A belong to the code: B would leave this screen, the last A would press the focused button
	if event is InputEventJoypadButton and (code == JOY_BUTTON_B or _konami == KONAMI_PAD.size()):
		get_viewport().set_input_as_handled()
	if _konami < KONAMI_KEYS.size():
		return
	_konami = 0
	PlaySettings.pact_unlocked = true
	_unlock(Hero.secret())

## A code went in: save it, add the hero's tile and pick him.
func _unlock(hero: Hero) -> void:
	PlaySettings.save()
	Sfx.play("crown", Vector2.INF, 0.0, 0.8)
	var tile := _make_tile(hero)
	_tiles_box.add_child(tile)
	tile.button_pressed = true
	_pick(hero)

func _ready() -> void:
	_solo_match = Net.solo
	_has_roster = not Net.roster.is_empty()
	_online = _has_roster and not _solo_match
	theme = ArenaUi.THEME   # the same button font and sizes as the menu screens
	_hero = Hero.by_id(Net.my_hero)

	_bg = Water.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.anchor_left = 0.5
	_stage.anchor_right = 0.5
	_stage.anchor_top = 0.5
	_stage.anchor_bottom = 0.5
	_stage.offset_left = -640.0
	_stage.offset_right = 640.0
	_stage.offset_top = -360.0
	_stage.offset_bottom = 360.0
	add_child(_stage)

	_rays = Rays.new()
	_rays.position = Vector2(620, 331)
	_stage.add_child(_rays)

	_glow_grad = Gradient.new()
	_glow_grad.offsets = PackedFloat32Array([0.0, 1.0])
	_glow_grad.colors = PackedColorArray([Color(1, 1, 1, 0.32), Color(1, 1, 1, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = _glow_grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	_glow = TextureRect.new()
	_glow.texture = gt
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.position = Vector2(340, 40)
	_glow.size = Vector2(560, 560)
	_stage.add_child(_glow)

	var title := CU.display("Pick your hero", 32)
	title.position = Vector2(40, 26)
	_stage.add_child(title)

	if _online:
		_ring = TimerRing.new()
		_ring.position = Vector2(322, 20)
		_stage.add_child(_ring)

	_build_grid()
	_build_big()
	_build_plate()
	_build_bottom()

	_stamp = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_border_width_all(6)
	sb.border_color = T.GOLD
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 4
	sb.content_margin_bottom = 10
	_stamp.add_theme_stylebox_override("panel", sb)
	_stamp.add_child(CU.display("LOCKED IN", 58, T.GOLD))
	_stamp.position = Vector2(470, 250)
	_stamp.rotation_degrees = -8.0
	_stamp.visible = false
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_stamp)

	var chat := ChatBox.new()   # online only (ChatBox.online_only)
	chat.bottom_margin = 130.0
	add_child(chat)

	get_tree().node_added.connect(_adopt_fx)
	if _has_roster:
		Net.roster_changed.connect(_refresh_status)

	var initial: Tile
	for tile in _tiles:
		if tile.hero.id == _hero.id:
			initial = tile
	if initial == null and not _tiles.is_empty():
		initial = _tiles[0]
		_hero = initial.hero
	if initial:
		initial.button_pressed = true
	_show_hero(_hero, false)
	_refresh_status()
	if DisplayServer.get_name() != "headless":
		call_deferred("_pv_build")

	if _online and (Net.dev_enet or Net.solo_auto):
		_on_lock()
	elif _solo_match and Net.solo_auto:
		call_deferred("_start_solo_match")
	if is_instance_valid(initial) and not initial.disabled:
		ArenaUi.defer_focus(initial)

# ---- building ---------------------------------------------------------------------------------------------------------

func _build_grid() -> void:
	_tiles_box = GridContainer.new()
	_tiles_box.columns = 4
	_tiles_box.add_theme_constant_override("h_separation", 8)
	_tiles_box.add_theme_constant_override("v_separation", 8)
	_tiles_box.position = Vector2(40, 92)
	_stage.add_child(_tiles_box)
	_tile_group = ButtonGroup.new()
	for hero in Hero.pickable():
		if _has_roster and Net.mode == GameMode.CROWN and hero.id not in GameMode.CROWN_HEROES:
			continue
		_tiles_box.add_child(_make_tile(hero))

func _make_tile(hero: Hero) -> Tile:
	var tile := Tile.new()
	tile.hero = hero
	tile.accent = hero.basic_color
	tile.portrait = ArenaUi.portrait(hero, Hero.COLOR_ORDER[0])
	tile.button_group = _tile_group
	tile.accessibility_name = hero.display_name
	tile.tooltip_text = hero.display_name
	tile.pressed.connect(func() -> void:
		UiTone.click()
		_pick(hero))
	tile.focus_entered.connect(func() -> void:
		if not _locked and _hero != hero:
			tile.button_pressed = true
			_pick(hero))
	_tiles.append(tile)
	return tile

func _build_big() -> void:
	_big_box = Control.new()
	_big_box.position = Vector2(390, 78)
	_big_box.size = Vector2(480, 480)
	_big_box.pivot_offset = Vector2(240, 240)
	_big_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_big_box)
	var shadow := Shadow.new()
	shadow.position = Vector2(240, 410)
	_big_box.add_child(shadow)
	_big = AnimatedSprite2D.new()
	_big.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_big.position = Vector2(240, 250)
	_big_box.add_child(_big)
	_big.animation_finished.connect(func() -> void:
		if _big.animation != &"idle":
			_big.play(&"idle"))
	var hit := Button.new()   # click the hero for an attack pose
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	hit.position = Vector2(100, 40)
	hit.size = Vector2(280, 400)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		hit.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	hit.pressed.connect(func() -> void:
		if not _locked and _big.sprite_frames and _big.sprite_frames.has_animation(&"cast"):
			_big.play(&"cast"))
	_big_box.add_child(hit)

	_name_label = CU.display("", 56)
	_name_label.position = Vector2(390, 540)
	_name_label.size = Vector2(480, 90)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.add_child(_name_label)

	var cc := CenterContainer.new()
	cc.position = Vector2(390, 630)
	cc.size = Vector2(480, 40)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(cc)
	_chip_panel = PanelContainer.new()
	_chip_style = StyleBoxFlat.new()
	_chip_style.content_margin_left = 14
	_chip_style.content_margin_right = 14
	_chip_style.content_margin_top = 4
	_chip_style.content_margin_bottom = 7
	_chip_panel.add_theme_stylebox_override("panel", _chip_style)
	_chip_label = CU.display("", 18, T.INK)
	_chip_panel.add_child(_chip_label)
	cc.add_child(_chip_panel)

func _build_plate() -> void:
	var plate := CU.plate(Vector4(14, 14, 14, 12))
	plate.position = Vector2(868, 20)
	plate.custom_minimum_size = Vector2(372, 560)
	plate.size = Vector2(372, 560)
	_stage.add_child(plate)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	plate.add_child(col)

	_description = CU.text("", 14, T.CREAM)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.add_theme_constant_override("line_spacing", 4)
	_description.custom_minimum_size = Vector2(344, 76)
	col.add_child(_description)

	_stats = Stats.new()
	col.add_child(_stats)

	var kit := HBoxContainer.new()
	kit.add_theme_constant_override("separation", 8)
	col.add_child(kit)
	for slot in ArenaUi.SKILL_SLOTS:
		var b := SkillBtn.new()
		b.slot = slot
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			UiTone.click()
			_select_skill(slot))
		kit.add_child(b)
		_skill_btns.append(b)
	for i in _skill_btns.size():
		_skill_btns[i].focus_neighbor_left = _skill_btns[i].get_path_to(_skill_btns[posmod(i - 1, _skill_btns.size())])
		_skill_btns[i].focus_neighbor_right = _skill_btns[i].get_path_to(_skill_btns[posmod(i + 1, _skill_btns.size())])

	# the skill demo box: a hero-coloured header over a screen with the arena behind the hero
	var demo := VBoxContainer.new()
	demo.add_theme_constant_override("separation", 0)
	col.add_child(demo)
	var head := PanelContainer.new()
	_demo_head = StyleBoxFlat.new()
	_demo_head.content_margin_left = 10
	_demo_head.content_margin_right = 10
	_demo_head.content_margin_top = 3
	_demo_head.content_margin_bottom = 4
	head.add_theme_stylebox_override("panel", _demo_head)
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 8)
	head.add_child(hh)
	_demo_name = CU.text("", 18, T.INK, T.TEXT_700)
	_demo_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(_demo_name)
	var keychip := PanelContainer.new()
	var ks := StyleBoxFlat.new()
	ks.bg_color = T.INK
	ks.content_margin_left = 6
	ks.content_margin_right = 6
	ks.content_margin_top = 1
	ks.content_margin_bottom = 2
	keychip.add_theme_stylebox_override("panel", ks)
	_demo_key = CU.text("", 12, T.CREAM, T.TEXT_700)
	keychip.add_child(_demo_key)
	keychip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(keychip)
	var pv := CU.text("Preview", 12, T.INK, T.TEXT_600)
	pv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(pv)
	demo.add_child(head)

	var screen := Control.new()
	screen.custom_minimum_size = Vector2(344, 150)
	screen.clip_contents = true
	demo.add_child(screen)
	_pv = SubViewport.new()
	_pv.size = CLIP_SIZE
	_pv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_pv.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	screen.add_child(_pv)
	var view := TextureRect.new()
	_view = view
	view.texture = _pv.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(view)
	var dim := ColorRect.new()   # the arena sits back, as in the design
	dim.color = Color(0.03, 0.09, 0.13, 0.4)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(dim)
	_demo_bar = ColorRect.new()
	_demo_bar.position = Vector2(0, 147)
	_demo_bar.size = Vector2(0, 3)
	_demo_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(_demo_bar)

	var tbox := PanelContainer.new()
	var tb := StyleBoxFlat.new()
	tb.bg_color = Color(0.03, 0.07, 0.1, 0.85)
	tb.set_border_width_all(2)
	tb.border_color = T.INK
	tb.content_margin_left = 10
	tb.content_margin_right = 10
	tb.content_margin_top = 6
	tb.content_margin_bottom = 7
	tbox.add_theme_stylebox_override("panel", tb)
	_demo_text = CU.text("", 14, T.CREAM)
	_demo_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_demo_text.custom_minimum_size = Vector2(320, 40)
	tbox.add_child(_demo_text)
	col.add_child(tbox)

func _build_bottom() -> void:
	_party = HBoxContainer.new()
	_party.add_theme_constant_override("separation", 6)
	_party.anchor_top = 1.0
	_party.anchor_bottom = 1.0
	_party.offset_left = 40.0
	_party.offset_top = -78.0
	_party.offset_bottom = -32.0
	_party.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_party)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	actions.anchor_left = 1.0
	actions.anchor_right = 1.0
	actions.anchor_top = 1.0
	actions.anchor_bottom = 1.0
	actions.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	actions.grow_vertical = Control.GROW_DIRECTION_BEGIN
	actions.offset_right = -40.0
	actions.offset_bottom = -30.0
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(actions)
	_back_btn = CU.button("Leave" if _has_roster else "Back", _go_back)
	actions.add_child(_back_btn)
	var lock_text := "Enter Gym" if not _has_roster else "Lock in"
	_lock_btn = CU.button(lock_text, _on_lock, "gold", 200)
	actions.add_child(_lock_btn)

	_status = CU.text("", 15, T.MUTED, T.TEXT_700)
	_status.anchor_left = 1.0
	_status.anchor_right = 1.0
	_status.anchor_top = 1.0
	_status.anchor_bottom = 1.0
	_status.offset_left = -440.0
	_status.offset_right = -40.0
	_status.offset_top = -112.0
	_status.offset_bottom = -90.0
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stage.add_child(_status)

# ---- showing a hero ---------------------------------------------------------------------------------------------------

func _pick(hero: Hero) -> void:
	if _locked:
		return
	if hero != _hero:
		_skill = 0   # a new hero opens on the left mouse button
	Net.set_hero(hero.id)
	_show_hero(hero, true)

func _show_hero(hero: Hero, animate: bool) -> void:
	if hero != _hero:
		_clips.clear()
		_rec_slot = -1
	_hero = hero
	var hc := hero.basic_color
	_glow_grad.colors = PackedColorArray([Color(hc, 0.32), Color(hc, 0.0)])
	_rays.col = Color(hc.lerp(Color.WHITE, 0.4), 0.05)
	_rays.queue_redraw()
	_name_label.text = hero.display_name
	_chip_label.text = hero.archetype
	_chip_style.bg_color = hc
	_demo_head.bg_color = hc
	_demo_bar.color = hc
	_description.text = hero.description.trim_prefix(hero.archetype + ". ")
	_stats.hero = hero
	_stats.queue_redraw()
	for b in _skill_btns:
		b.hero = hero
		b.queue_redraw()
	for t in _tiles:
		t.queue_redraw()
	_big_dirs = hero.dir_frames(Hero.COLOR_ORDER[0])
	var face := SheetFrames.facing_index(Vector2.DOWN)
	_big.sprite_frames = _big_dirs[face]
	var tex := _big.sprite_frames.get_frame_texture(&"idle", 0)
	if tex:
		var s := BIG_PX / float(tex.get_height())
		_big.scale = Vector2(s, s)
	_big.play(&"idle")
	if animate:
		_big_box.modulate.a = 0.0
		_big_box.position.x = 350.0
		_big_box.scale = Vector2(0.9, 0.9)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_big_box, "position:x", 390.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_big_box, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_big_box, "modulate:a", 1.0, 0.15)
		UiTone.hover()
	_select_skill(_skill)
	_refresh_party()

func _select_skill(slot: int) -> void:
	_skill = slot
	for b in _skill_btns:
		b.button_pressed = b.slot == slot
	var info := ArenaUi.skill_info(_hero, slot)
	_demo_name.text = info[0]
	_demo_key.text = ArenaUi.skill_key(slot, 0)
	_demo_text.text = info[1]
	_play_demo()

## The preview is the game itself, recorded: each skill is played once in a small gym room (a scripted hero on three
## dummies) while the viewport is captured; the take then loops in the preview like a video. Takes are kept per hero.
func _pv_build() -> void:
	_pv_map = WorldMap.new()
	_pv.add_child(_pv_map)
	_pv_map.generate_gym()
	_pv_cam = Camera2D.new()
	_pv_cam.zoom = Vector2(0.75, 0.75)   # the whole room, so every projectile and field shows
	_pv.add_child(_pv_cam)
	_pv_cam.make_current()
	for c in _pv_map.get_children():
		_pv_base[c] = true
	_play_demo()

## Spells add their projectiles and effects to the current scene, which is this screen: move them into the preview room,
## where they are drawn in the window and can hit the dummies.
func _adopt_fx(node: Node) -> void:
	if is_instance_valid(_pv_map) and node is Node2D and node.get_parent() == self:
		node.reparent.call_deferred(_pv_map)

func _pv_spawn() -> void:
	for c in _pv_map.get_children():   # last take's hero, dummies, fields and projectiles
		if not _pv_base.has(c):
			c.queue_free()
	_pv_dummies.clear()
	var base := _pv_map.spawn_point
	var gap := clampf(_hero.attack_range * 0.5, 70.0, 150.0)   # melee heroes stand close, casters back
	for off: Vector2 in [Vector2(gap, 0), Vector2(gap + 50, -46), Vector2(gap + 40, 50)]:
		var d := Dummy.new()
		d.position = base + off
		d.aim_dir = Vector2.LEFT
		d.ready.connect(func() -> void:
			if d._label:
				d._label.visible = false)   # no DPS read-out in the preview
		_pv_map.add_child(d)
		_pv_dummies.append(d)
	var p := Player.new()
	p.hero = _hero
	p.display_name = ""
	p.position = base
	_pv_brain = PreviewBrain.new()
	_pv_brain._p = p
	_pv_brain.target = _pv_dummies[0]
	_pv_brain.slot = _rec_slot
	p.ai = _pv_brain
	_pv_map.add_child(p)
	_pv_player = p
	_pv_cam.position = base + Vector2((gap + 50.0) * 0.5 + 10.0, 0.0)

## Shows the clip of the open skill; records it first (live, with a fresh room) when there is none yet.
func _play_demo() -> void:
	if _pv_map == null or _rec_slot == _skill:
		return
	_rec_slot = -1
	if _clips.has(_skill):
		_clip = _clips[_skill]
		_play_t = 0.0
		_view.texture = _clip[0]
		_pv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_pv_map.process_mode = Node.PROCESS_MODE_DISABLED
		return
	_clip = []
	_rec.clear()
	_rec_slot = _skill
	_rec_t = 0.0
	_rec_next = 0.0
	_take_len = TAKES[_skill]
	_pv_map.process_mode = Node.PROCESS_MODE_INHERIT
	_pv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.texture = _pv.get_texture()
	_pv_spawn()

func _tick_preview(delta: float) -> void:
	if _rec_slot >= 0:
		_rec_t += delta
		if _rec_t >= _rec_next:
			_rec_next += 1.0 / CLIP_FPS
			var img := _pv.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			_rec.append(ImageTexture.create_from_image(img))
		if _rec_t >= _take_len and _rec.size() > 4:
			_clips[_rec_slot] = _rec.duplicate()
			_rec_slot = -1
			_play_demo()
	elif not _clip.is_empty():
		_play_t = fmod(_play_t + delta, _clip.size() / CLIP_FPS)
		_view.texture = _clip[mini(int(_play_t * CLIP_FPS), _clip.size() - 1)]
	var frac := _rec_t / _take_len if _rec_slot >= 0 else _play_t / maxf(_clip.size() / CLIP_FPS, 0.1)
	_demo_bar.size.x = 344.0 * clampf(frac, 0.0, 1.0)

func _step_skill(direction: int) -> void:
	_select_skill(posmod(_skill + direction, ArenaUi.SKILL_SLOTS))

# ---- actions ----------------------------------------------------------------------------------------------------------

func _go_back() -> void:
	if _has_roster:
		Net.leave()
	else:
		Wipe.scene(Net.MENU_SCENE)

func _unhandled_input(event: InputEvent) -> void:
	if ChatBox.typing:
		return
	var key := event as InputEventKey
	if key and key.pressed and not key.echo:
		if key.keycode in [KEY_Q, KEY_E]:
			_step_skill(-1 if key.keycode == KEY_Q else 1)
			get_viewport().set_input_as_handled()
			return
		if key.keycode >= KEY_1 and key.keycode <= KEY_4:
			_select_skill(key.keycode - KEY_1)
			get_viewport().set_input_as_handled()
			return
	var pad := event as InputEventJoypadButton
	if pad and pad.pressed and pad.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_step_skill(-1 if pad.button_index == JOY_BUTTON_LEFT_SHOULDER else 1)
		get_viewport().set_input_as_handled()
		return
	if ArenaUi.back_pressed(event) and not ChatBox.typing:
		get_viewport().set_input_as_handled()
		_go_back()

func _start_solo_match() -> void:
	Wipe.to(Net.enter_arena)

func _on_lock() -> void:
	if not _has_roster:
		Wipe.scene("res://scenes/gym.tscn")
		return
	if _solo_match:
		if _locked:
			return
		_set_locked(true)
		get_tree().create_timer(0.8).timeout.connect(_start_solo_match)
		return
	_set_locked(not _locked)
	Net.set_ready(_locked)
	_refresh_status()

func _set_locked(on: bool) -> void:
	_locked = on
	for t in _tiles:
		t.disabled = on
		t.queue_redraw()
	_lock_btn.text = "Unlock" if on else "Lock in"
	if on:
		UiTone.ok()
		_stamp.visible = true
		_stamp.pivot_offset = _stamp.size / 2.0
		_stamp.scale = Vector2(2.4, 2.4)
		_stamp.modulate.a = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_stamp, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_stamp, "modulate:a", 1.0, 0.12)
		_shake()
	else:
		_stamp.visible = false

func _shake() -> void:
	var tw := create_tween()
	for i in 5:
		tw.tween_property(_stage, "position", Vector2(randf_range(-6, 6), randf_range(-5, 5)), 0.04)
	tw.tween_property(_stage, "position", Vector2.ZERO, 0.05)

func _refresh_status() -> void:
	_refresh_party()
	if not _has_roster or not is_instance_valid(_status):
		return
	var n_ready := 0
	var bots := 0
	for id: int in Net.roster:
		var member: Dictionary = Net.roster[id]
		if _solo_match and id == Net.local_id():
			continue
		if _solo_match:
			bots += 1
		if member.ready:
			n_ready += 1
	_status.text = "%d bot opponents" % bots if _solo_match else "%d of %d players ready" % [n_ready, Net.roster.size()]
	if _online and _locked:
		_lock_btn.text = "Waiting %d/%d" % [n_ready, Net.roster.size()]

## The lobby strip: who is in, with their picks (a solo match hides the bots until the arena loads).
func _refresh_party() -> void:
	if not is_instance_valid(_party):
		return
	for c in _party.get_children():
		_party.remove_child(c)
		c.queue_free()
	var lbl := CU.text("Lobby", 13, T.MUTED, T.TEXT_700)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_party.add_child(lbl)
	if not _has_roster:
		_party.add_child(_party_chip(_hero, true, false, "YOU"))
		return
	var ids := Net.roster.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return Net.roster[a].slot < Net.roster[b].slot)
	for id: int in ids:
		var member: Dictionary = Net.roster[id]
		var me: bool = id == Net.local_id()
		if _solo_match and not me:
			_party.add_child(_party_chip(null, false, false, ""))
			continue
		var h := _hero if me else Hero.by_id(member.hero)
		_party.add_child(_party_chip(h, me, member.ready, "YOU" if me else ""))

func _party_chip(hero: Hero, me: bool, is_ready: bool, tag: String) -> Control:
	var c := PartyChip.new()
	c.hero = hero
	c.me = me
	c.done = is_ready
	c.tag = tag
	if hero:
		c.portrait = ArenaUi.portrait(hero, Hero.COLOR_ORDER[0])
	return c

func _process(delta: float) -> void:
	if _pv_map:
		_tick_preview(delta)
	if not _online:
		return
	_time_left = maxf(_time_left - delta, 0.0)
	_ring.frac = _time_left / PICK_TIME
	_ring.secs = ceili(_time_left)
	_ring.queue_redraw()
	if multiplayer.is_server() and (Net.all_ready() or _time_left <= 0.0):
		Net.enter_arena()

# ---- parts ------------------------------------------------------------------------------------------------------------

## The faint teal water behind everything: horizontal bands every 48 px, thin verticals every 36 px.
class Water extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#0b2230"))
		var y := 0.0
		while y < size.y:
			draw_rect(Rect2(0, y, size.x, 6), Color(0.1, 0.35, 0.4, 0.14))
			y += 48.0
		var x := 0.0
		while x < size.x:
			draw_rect(Rect2(x, 0, 1, size.y), Color(1, 1, 1, 0.025))
			x += 36.0

## Slowly turning light rays (one turn per 40 s) in the hero's colour.
class Rays extends Node2D:
	var col := Color(1, 1, 1, 0.05)

	func _process(delta: float) -> void:
		rotation += delta * TAU / 40.0

	## 30 thin wedges (6 deg lit, 6 deg dark), solid out to 155 px and fading to nothing at 310 px: a fixed-size burst, not full screen.
	func _draw() -> void:
		var n := 30
		var inner := 155.0
		var outer := 310.0
		var clear := Color(col, 0.0)
		for i in n:
			var a0 := i * TAU / n
			var a1 := a0 + deg_to_rad(6.0)
			var d0 := Vector2.from_angle(a0)
			var d1 := Vector2.from_angle(a1)
			draw_polygon(PackedVector2Array([Vector2.ZERO, d0 * inner, d1 * inner]), PackedColorArray([col, col, col]))
			draw_polygon(PackedVector2Array([d0 * inner, d0 * outer, d1 * outer, d1 * inner]), PackedColorArray([col, clear, clear, col]))

class PreviewBrain extends BotBrain:
	var slot := 0
	var target: Node2D
	var _t := 0.0
	var _casts := 0

	func on_spell_cast(cast_slot: int) -> void:
		if cast_slot == (1 if slot == 1 else (2 if slot == 3 else 0)):
			_casts += 1

	func think(delta: float) -> void:
		_t += delta
		move = Vector2.ZERO
		if is_instance_valid(target):
			aim_pos = target.global_position
		held.fill(false)
		var idx := 0
		if slot == 1:
			idx = 1
		elif slot == 3 and _p.hero.ult_skill != "":
			idx = 2
		# the basic gets a few casts; a skill is held until it goes out once (a drawn bow needs the hold), then let go
		var drawing: bool = _p._charge_slot == idx   # a drawn bow keeps the hold until it is loosed
		held[idx] = _t >= 0.4 and (_t <= 1.9 if idx == 0 else (_casts == 0 and (_t <= 1.4 or drawing) and _t <= 3.0))
		for i in range(1, _p.cooldowns.size()):
			_p.cooldowns[i] = minf(_p.cooldowns[i], 0.9)
		_p.ult_charge = _p.hero.ult_cost if (_casts == 0 and _t < 1.5) else 0.0   # the ult charge is there for one cast only

class Shadow extends Node2D:
	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.2))
		for i in 6:
			draw_circle(Vector2.ZERO, 110.0 - i * 16.0, Color(0, 0, 0, 0.07))

## The 30 s countdown: a gold pie that drains, the seconds in the middle.
class TimerRing extends Control:
	var frac := 1.0
	var secs := 30

	func _init() -> void:
		custom_minimum_size = Vector2(50, 50)
		size = Vector2(50, 50)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size / 2.0
		draw_circle(c, 25.0, Color("#0b141b"))
		var steps := maxi(int(64.0 * frac), 2)
		if frac >= 0.999:
			draw_circle(c, 25.0, Color("#f0b545"))
		elif frac > 0.01:
			var pts := PackedVector2Array([c])
			for i in steps + 1:
				pts.append(c + Vector2.from_angle(-PI / 2.0 + TAU * frac * i / steps) * 25.0)
			draw_colored_polygon(pts, Color("#f0b545") if secs > 5 else Color("#ff6a4d"))
		draw_circle(c, 19.5, Color("#1a2c3a"))
		var f := ChitaTheme.DISPLAY
		var txt := str(secs)
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(f, Vector2(c.x - w / 2.0, c.y + 7.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ChitaTheme.CREAM)

## One hero in the grid: portrait (dim until hover or pick), a name strip, lifts 3 px when lit.
class Tile extends Button:
	var hero: Hero
	var portrait: Texture2D
	var accent := Color.WHITE
	var lift := 0.0:
		set(v):
			lift = v
			queue_redraw()
	var _tw: Tween

	func _init() -> void:
		custom_minimum_size = Vector2(86, 98)
		toggle_mode = true

	func _ready() -> void:
		focus_mode = Control.FOCUS_ALL
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(state, empty)
		mouse_entered.connect(func() -> void:
			if not disabled:
				UiTone.hover()
			_sync())
		mouse_exited.connect(_sync)
		focus_entered.connect(_sync)
		focus_exited.connect(_sync)
		toggled.connect(func(_on: bool) -> void: _sync())
		button_down.connect(_sink)
		button_up.connect(_sync)

	func _sink() -> void:   # a press sinks 3px, like every other button
		if _tw:
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "lift", 3.0, 0.08)

	func _sync() -> void:
		var up := (is_hovered() or button_pressed or has_focus()) and not disabled
		if _tw:
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "lift", -3.0 if up else 0.0, 0.08)
		queue_redraw()

	func _draw() -> void:
		var o := Vector2(0, lift)
		var lit := is_hovered() or button_pressed or has_focus()
		var ink := Color("#0b141b")
		draw_rect(Rect2(o, size), ink)
		draw_rect(Rect2(o + Vector2(3, 3), size - Vector2(6, 6)), Color("#1a2c3a"))
		if portrait and hero:
			var tint := Color.WHITE if lit else Color(0.72, 0.78, 0.8)
			draw_texture_rect(portrait, Rect2(o + Vector2(3, 3), Vector2(size.x - 6, size.x - 6)), false, tint)
		var strip := Rect2(o + Vector2(0, size.y - 17), Vector2(size.x, 17))
		draw_rect(strip, accent if button_pressed else ink)
		var font := ChitaTheme.TEXT_600
		var base := strip.get_center().y + (font.get_ascent(12) - font.get_descent(12)) * 0.5
		draw_string(font, Vector2(strip.position.x, roundf(base)), hero.display_name if hero else "", HORIZONTAL_ALIGNMENT_CENTER, size.x, 12,
			ink if button_pressed else Color("#9fb2ba"))
		if button_pressed:
			draw_rect(Rect2(o + Vector2(1.5, 1.5), size - Vector2(3, 3)), accent, false, 3.0)
			draw_rect(Rect2(o + Vector2(4, 4), Vector2(size.x - 8, size.x - 8)), Color("#f1ead0"), false, 2.0)
		if disabled and not button_pressed:
			draw_rect(Rect2(o, size), Color(0, 0, 0, 0.35))

## Health, speed and reach: a label, a 12-segment bar scaled to the best hero, the number.
class Stats extends Control:
	var hero: Hero

	func _init() -> void:
		custom_minimum_size = Vector2(344, 74)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if hero == null:
			return
		var tops := [1.0, 1.0, 1.0]
		for h: Hero in Hero.all():
			tops = [maxf(tops[0], h.max_hp), maxf(tops[1], h.speed), maxf(tops[2], h.attack_range)]
		var vals := [hero.max_hp, hero.speed, hero.attack_range]
		var names := ["Health", "Speed", "Reach"]
		var cols := [Color("#ff5864"), Color("#46e2c6"), Color("#f0b545")]
		for i in 3:
			var y := i * 25.0
			draw_string(ChitaTheme.TEXT_600, Vector2(0, y + 16), names[i], HORIZONTAL_ALIGNMENT_LEFT, 58, 13, Color("#9fb2ba"))
			var bar := Rect2(58, y + 3, 252, 12)
			draw_rect(bar, Color("#0b141b"))
			var fill := clampf(float(vals[i]) / float(tops[i]), 0.05, 1.0)
			draw_rect(Rect2(bar.position + Vector2(0, 2), Vector2(bar.size.x * fill, 8)), cols[i])
			for k in range(1, 12):
				draw_rect(Rect2(bar.position.x + k * 21.0 - 1.5, bar.position.y, 3, 12), Color("#0b141b"))
			draw_rect(bar, Color("#0b141b"), false, 2.0)
			var df := ChitaTheme.DISPLAY
			var txt := str(int(vals[i]))
			var tw := df.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			draw_string(df, Vector2(size.x - tw, y + 15), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f1ead0"))

## One kit slot: icon on top, its key under it; lifts and gets a cream border while its text is open.
class SkillBtn extends Button:
	var slot := 0
	var hero: Hero
	var lift := 0.0:
		set(v):
			lift = v
			queue_redraw()
	var _tw: Tween

	func _init() -> void:
		custom_minimum_size = Vector2(80, 78)

	func _ready() -> void:
		focus_mode = Control.FOCUS_ALL
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(state, empty)
		mouse_entered.connect(func() -> void:
			UiTone.hover()
			_sync())
		mouse_exited.connect(_sync)
		focus_entered.connect(_sync)
		focus_exited.connect(_sync)
		toggled.connect(func(_on: bool) -> void: _sync())
		button_down.connect(_sink)
		button_up.connect(_sync)

	func _sink() -> void:   # a press sinks 3px, like every other button
		if _tw:
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "lift", 3.0, 0.08)

	func _sync() -> void:
		var up := is_hovered() or button_pressed or has_focus()
		if _tw:
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "lift", -3.0 if up else 0.0, 0.08)
		queue_redraw()

	func _draw() -> void:
		if hero == null:
			return
		var o := Vector2(0, lift)
		draw_rect(Rect2(o, size), Color("#0b141b"))
		draw_rect(Rect2(o + Vector2(3, 3), size - Vector2(6, 6)), Color("#233a4c") if button_pressed else Color("#1a2c3a"))
		var r := Rect2(o + Vector2(roundf(size.x / 2.0 - 25.0), 5.0), Vector2(50, 50))
		ArenaUi.draw_skill(self, hero, slot, r)
		draw_string(ChitaTheme.TEXT_700, o + Vector2(0, size.y - 9.0), ArenaUi.skill_key(slot, 0), HORIZONTAL_ALIGNMENT_CENTER, size.x, 11,
			Color("#f1ead0") if button_pressed else Color("#9fb2ba"))
		if button_pressed:
			draw_rect(Rect2(o + Vector2(1.5, 1.5), size - Vector2(3, 3)), Color("#f1ead0"), false, 3.0)

## A lobby member in the bottom-left strip: portrait with a hero-coloured border, "?" when hidden.
class PartyChip extends Control:
	var hero: Hero
	var portrait: Texture2D
	var me := false
	var done := false
	var tag := ""
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(46, 46)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if hero == null:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var ink := Color("#0b141b")
		draw_rect(Rect2(Vector2.ZERO, size), ink)
		draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), Color("#1a2c3a"))
		if hero == null:
			var a := 0.5 + 0.5 * sin(_t * 3.0)
			draw_string(ChitaTheme.DISPLAY, Vector2(0, 31), "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color(0.62, 0.7, 0.73, 0.4 + 0.5 * a))
			return
		if portrait:
			draw_texture_rect(portrait, Rect2(Vector2(3, 3), size - Vector2(6, 6)), false)
		draw_rect(Rect2(Vector2.ZERO, size), hero.basic_color, false, 3.0)
		if tag != "":
			draw_rect(Rect2(Vector2(0, size.y - 13), Vector2(size.x, 13)), hero.basic_color)
			draw_string(ChitaTheme.TEXT_700, Vector2(0, size.y - 3), tag, HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, ink)
		if done:
			draw_rect(Rect2(Vector2(size.x - 12, 0), Vector2(12, 12)), Color("#9fdc6f"))
