class_name DraftShop extends Control
## The Draft Rounds shop in the prototype's style (#shop): the arena dimmed behind a header (Match HP, purse, clock), four
## offer cards with their own lock, your build as chips, Reroll and Ready. Between rounds Ready (or the clock running out)
## sends the build to the host and, after a fight, it first asks for the big reward. In a creep round ("live") it opens over
## the running game: the hero stands still while it is up and every purchase counts at once. It only edits DraftRounds.shop.

const T := preload("res://scripts/ui/chita_theme.gd")
const CU := preload("res://scripts/ui/chita_ui.gd")
const SOFT := preload("res://assets/ui/menu/soft_dim.gdshader")
const CARD_W := 285.0
const CARD_H := 360.0
const UPGRADE := {"w": "+35% damage, 10% faster.", "s": "+35% damage, 10% shorter cooldown.",
	"u": "Stronger, and charges 15% faster."}

var rounds: DraftRounds
var live := false      ## opened during a creep round

var _heading := ""
var _income := 0
var _done := false
var _busy := false     ## a card is flying off after a purchase
var _bg: TextureRect
var _scrim: ColorRect
var _head: Head
var _cards: Array[ShopCard] = []
var _build: BuildPlate
var _acts: HBoxContainer
var _reroll_button: ChitaButton
var _ready_button: ChitaButton
var _clock_left := 0.0
var _clock_max := 1.0
var _gold_shown := 0.0
var _new_chip := ""
var _rewarding := false

static var _coin_tex: Texture2D
static var _glows := {}

## The little pixel coin of the prototype (.coin), 8 x 8, drawn at 3x.
static func coin() -> Texture2D:
	if _coin_tex == null:
		var rows := ["..oooo..", ".oggggo.", "oghgggco", "oghgggco", "ogggggco", "ogggggco", ".occcco.", "..oooo.."]
		var key := {"o": T.INK, "g": T.GOLD, "h": T.GOLD_HI, "c": Color("#d99a2c")}
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		for y in 8:
			for x in 8:
				var ch: String = rows[y][x]
				img.set_pixel(x, y, key[ch] if key.has(ch) else Color(0, 0, 0, 0))
		_coin_tex = ImageTexture.create_from_image(img)
	return _coin_tex

static func glow(c: Color) -> Texture2D:
	var k := c.to_html()
	if not _glows.has(k):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.65])
		g.colors = PackedColorArray([Color(c, 0.35), Color(c, 0.0)])
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 128
		tex.height = 128
		_glows[k] = tex
	return _glows[k]

func _ready() -> void:
	theme = ArenaUi.THEME
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim = ColorRect.new()
	_scrim.color = Color(0.02, 0.05, 0.07, 0.6)
	_scrim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)
	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_bg.pivot_offset = Vector2(640, 360)
	_bg.scale = Vector2.ONE * 1.05
	var mat := ShaderMaterial.new()
	mat.shader = SOFT
	mat.set_shader_parameter("radius", 6.0)
	mat.set_shader_parameter("bright", 0.35)
	_bg.material = mat
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_head = Head.new()
	_head.shop = self
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_head)
	_build = BuildPlate.new()
	_build.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_build)
	_acts = HBoxContainer.new()
	_acts.add_theme_constant_override("separation", 12)
	_acts.alignment = BoxContainer.ALIGNMENT_END
	_acts.position = Vector2(1280 - 40 - 420, 720 - 28 - 64)
	_acts.size = Vector2(420, 64)
	add_child(_acts)
	_reroll_button = CU.button("Reroll", _reroll, "", 0.0)
	_reroll_button.glyph = coin()
	_reroll_button.glyph_scale = 2.0
	_reroll_button.custom_minimum_size.y = 64
	_acts.add_child(_reroll_button)
	_ready_button = CU.button("Ready", _ready_up, "gold", 170.0)
	_ready_button.add_theme_font_size_override("font_size", 26)
	_ready_button.custom_minimum_size = Vector2(170, 64)
	_acts.add_child(_ready_button)
	visible = false

func open(heading: String, income: int) -> void:
	_heading = heading
	_income = income
	_show(false)

func open_live() -> void:
	_heading = "Shop"
	_show(true)

func _show(over_the_game: bool) -> void:
	live = over_the_game
	_done = false
	_busy = false
	visible = true
	_clock_max = 1.0
	_gold_shown = float(rounds.shop.gold)
	_scrim.visible = live
	_bg.visible = not live
	if not live:
		var path := "res://assets/ui/menu/arenas/arena_%d.jpg" % Net.arena
		_bg.texture = load(path) if ResourceLoader.exists(path) else load("res://assets/ui/menu/arena.jpg")
	_new_chip = ""
	_rebuild(0, true)

func close() -> void:
	visible = false

## Gold changed under an open shop (a creep died): redraw, keeping the focus.
func refresh() -> void:
	if visible and not _busy:
		var at := maxi(_cards.find(get_viewport().gui_get_focus_owner() as ShopCard), 0)
		_rebuild(at, false)

func _process(delta: float) -> void:
	if not visible:
		return
	_clock_left = rounds.arena._time_left
	_clock_max = maxf(_clock_max, _clock_left)
	_gold_shown = move_toward(_gold_shown, float(rounds.shop.gold), maxf(absf(float(rounds.shop.gold) - _gold_shown), 1.0) * delta / 0.3)
	_head.queue_redraw()
	if _clock_left <= 0.0 and not _done and not live:
		_ready_up()

func _ready_up() -> void:
	if _done:
		return
	_done = true
	UiTone.ok()
	rounds.submit()
	if visible:   # in a solo match the next round starts only after SHOP_MIN: the panel stays, greyed out
		_rebuild(0, false)

func _buy(i: int) -> void:
	if _done or _busy or i >= _cards.size():
		return
	var shop := rounds.shop
	var id: String = shop.offers[i]
	if id == "":
		return
	if shop.gold < Draft.cost(id):
		_cards[i].shake()
		UiTone.no()
		_head.say("Need %d more gold" % (Draft.cost(id) - shop.gold))
		return
	var cost := Draft.cost(id)
	if not shop.buy(i):
		_cards[i].shake()
		UiTone.no()
		return
	Sfx.play("coin")
	if live:
		rounds.bought()
	_head.floater("-%d" % cost)
	_cards[i].fly()
	_busy = true
	await get_tree().create_timer(0.33).timeout
	_busy = false
	if visible:
		_new_chip = id
		_rebuild(i, false)

func _reroll() -> void:
	if _done or _busy:
		return
	if rounds.shop.gold < Draft.REROLL_COST:
		UiTone.no()
		_head.say("Need %d gold to reroll" % Draft.REROLL_COST)
		return
	if rounds.shop.reroll():
		Sfx.play("pickup")
		_head.floater("-%d" % Draft.REROLL_COST)
		UiTone.click()
		_rebuild(0, true)
		ArenaUi.defer_focus(_reroll_button)

func _take(i: int) -> void:
	if _done:
		return
	if rounds.shop.take_reward(i):
		Sfx.play("crown")
		_new_chip = ""
		_rebuild(0, true)

func _lock(i: int) -> void:
	if _done or _busy:
		return
	rounds.shop.toggle_lock(i)
	UiTone.click()
	_rebuild(i, false)

## Redraws from the shop's state; `focus` is the card that keeps the keyboard / gamepad focus, `animate` deals the cards in.
func _rebuild(focus: int, animate: bool) -> void:
	for c in _cards:
		c.queue_free()
	_cards.clear()
	var shop := rounds.shop
	_rewarding = not shop.rewards.is_empty() and not live
	var n := shop.rewards.size() if _rewarding else shop.offers.size()
	var total := n * CARD_W + (n - 1) * 20.0
	var x0 := (1280.0 - total) * 0.5 if _rewarding else 40.0
	var w := CARD_W if _rewarding else (1200.0 - 60.0) / 4.0
	for i in n:
		var c := ShopCard.new()
		c.size = Vector2(w, CARD_H)
		c.position = Vector2(x0 + i * (w + 20.0), 126)
		_cards.append(c)
		if _rewarding:
			_fill_reward(c, i)
			c.pressed.connect(_take.bind(i))
		else:
			_fill_offer(c, i)
			c.pressed.connect(_buy.bind(i))
			c.lock_pressed.connect(_lock.bind(i))
		c.disabled = _done
		if animate:
			c.play_in(i * 0.06)
		add_child(c)   # after it is filled: it builds its lock button when it enters the tree
	_head.refresh_texts(_heading, _income, _rewarding)
	_build.visible = not _rewarding
	_build.set_build(shop.build, _new_chip)
	_new_chip = ""
	_acts.visible = true
	_reroll_button.visible = not _rewarding
	_reroll_button.text = "Reroll   %d" % Draft.REROLL_COST
	_reroll_button.disabled = _done or not shop.can_reroll()
	_ready_button.visible = not _rewarding
	_ready_button.text = "Close  (B)" if live else ("Waiting" if _done else "Ready")
	_ready_button.disabled = _done
	if not _cards.is_empty():
		ArenaUi.defer_focus(_cards[clampi(focus, 0, _cards.size() - 1)])
		_cards[clampi(focus, 0, _cards.size() - 1)].call_deferred("grab_focus")

func _fill_offer(c: ShopCard, i: int) -> void:
	var shop := rounds.shop
	var id: String = shop.offers[i]
	if id == "":
		c.sold = true
		c.visible = false
		c.disabled = true
		return
	var level := Draft.level_of(shop.build, id)
	var mx := Draft.max_level(id)
	c.kc = Draft.color(id)
	c.kind_name = Draft.KIND_NAMES[Draft.kind(id)]
	c.item_name = Draft.title(id)
	c.art = item_icon(id)
	c.glyph_text = Draft.short_name(id)
	c.pips = mx
	c.pips_on = level
	c.lv_text = "New" if level == 0 else ("Max level" if level >= mx else "Owned: upgrades to Lv %d" % (level + 1))
	c.body = _about(id)
	c.tooltip_text = c.body
	c.price = Draft.cost(id)
	c.poor = shop.gold < c.price
	c.locked = id in shop.locked
	c.can_lock = not _done
	c.disabled = _done or not shop.can_buy(i) and not c.poor

func _fill_reward(c: ShopCard, i: int) -> void:
	var reward: Dictionary = rounds.shop.rewards[i]
	var id: String = reward.id
	c.price = -2   # "Take"
	if id == "":
		c.kc = T.GOLD
		c.kind_name = "Bounty"
		c.item_name = "%d gold" % reward.gold
		c.glyph_text = "$"
		c.lv_text = ""
		c.body = "Straight into your purse."
		return
	var level := Draft.level_of(rounds.shop.build, id)
	c.kc = Draft.color(id)
	c.kind_name = Draft.KIND_NAMES[Draft.kind(id)]
	c.item_name = Draft.title(id)
	c.art = item_icon(id)
	c.glyph_text = Draft.short_name(id)
	c.pips = Draft.max_level(id)
	c.pips_on = level
	c.lv_text = "Lv %d > %d" % [level, level + int(reward.levels)] if level > 0 else "free, Lv %d" % int(reward.levels)
	c.body = _about(id)
	c.tooltip_text = c.body

func _about(id: String) -> String:
	var about := Draft.describe(id)
	if Draft.level_of(rounds.shop.build, id) > 0:
		about = UPGRADE.get(Draft.kind(id), about)
	var old := Draft.replaces(rounds.shop.build, id)
	if old != "":
		about = "Swaps out %s.  %s" % [Draft.title(old), about]
	return about

## The art for an item: a hero's own skill or ult icon; weapons, passives and stats have none and show their initials.
static func item_icon(id: String) -> Texture2D:
	match Draft.kind(id):
		"s":
			var owner := Hero.owner_of(Draft.key(id))
			return ArenaUi.skill_icon(owner, 1) if owner and ArenaUi.has_kit_art(owner) else null
		"u":
			var owner := Hero.owner_of(FsLoot.ULTS.get(Draft.key(id), ""))
			return ArenaUi.ult_icon(owner) if owner else null
	return null

# ---- parts --------------------------------------------------------------------------------------------------------------

## A plate drawn at a rect, then the bits drawn on it by the callers below.
class Head extends Control:
	var shop: DraftShop
	var _sub := ""
	var _note := ""
	var _say := ""
	var _say_t := 0.0
	var _floaters: Array = []   ## [text, born]

	func refresh_texts(heading: String, income: int, rewarding: bool) -> void:
		if rewarding:
			_sub = "Pick your reward"
			_note = ""
			return
		_sub = heading if heading != "Shop" else ""
		if shop.live:
			_note = "Creeps pay gold. You stand still while shopping."
		else:
			_note = "+%d this round.  Save for interest: +%d next time." % [income, Draft.interest(shop.rounds.shop.gold)]

	func say(text: String) -> void:
		_say = text
		_say_t = 1.8

	func floater(text: String) -> void:
		_floaters.append([text, Time.get_ticks_msec() / 1000.0])

	func _process(delta: float) -> void:
		_say_t = maxf(_say_t - delta, 0.0)

	func _draw() -> void:
		var now := Time.get_ticks_msec() / 1000.0
		draw_string(T.DISPLAY, Vector2(40, 26 + 34), "Shop", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, T.CREAM)
		var line_y := 26.0 + 34.0 + 22.0
		if _sub != "":
			draw_string(T.TEXT_600, Vector2(40, line_y), _sub, HORIZONTAL_ALIGNMENT_LEFT, 640, 16, T.MUTED)
			line_y += 20.0
		var say_on := _say_t > 0.0
		var line := _say if say_on else _note
		if line != "":
			draw_string(T.TEXT_600, Vector2(40, line_y), line, HORIZONTAL_ALIGNMENT_LEFT, 640, 15, T.CORAL if say_on else T.MUTED)
		# right to left: the clock, the purse, Match HP
		var cx := 1280.0 - 40.0 - 31.0
		_clock_ring(Vector2(cx, 26 + 31))
		var gold := roundi(shop._gold_shown)
		var gw := 24.0 + 10.0 + T.DISPLAY.get_string_size(str(gold), HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var pw := gw + 36.0
		var px := cx - 31.0 - 20.0 - pw
		var plate := Rect2(px, 26, pw, 62)
		CU.draw_plate(self, plate)
		draw_texture_rect(DraftShop.coin(), Rect2(px + 18, 26 + 19, 24, 24), false)
		draw_string(T.DISPLAY, Vector2(px + 18 + 34, 26 + 41), str(gold), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, T.GOLD_HI)
		for f in _floaters:   # the "-N" that rises off the purse after a spend
			var age: float = now - f[1]
			if age < 0.7:
				draw_string(T.DISPLAY, Vector2(px + pw - 40, 26 + 62 + 6 + age * 30.0), f[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(T.CORAL, 1.0 - age / 0.7))
		_floaters = _floaters.filter(func(f: Array) -> bool: return now - f[1] < 0.7)
		var me := Net.local_id()
		var hp := float(shop.rounds.arena._score.get(me, Draft.MATCH_HP))
		var label := "Match HP"
		var bw := 150.0
		var mw := 16.0 + T.DISPLAY.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 10.0 + bw + 10.0 + 44.0 + 16.0
		var mx := px - 20.0 - mw
		CU.draw_plate(self, Rect2(mx, 26, mw, 62))
		var tx := mx + 16.0
		draw_string(T.DISPLAY, Vector2(tx, 26 + 38), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, T.CREAM)
		var bx := tx + T.DISPLAY.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 10.0
		draw_rect(Rect2(bx - 3, 26 + 22 - 3, bw + 6, 24), T.INK)
		draw_rect(Rect2(bx, 26 + 22, bw, 18), Color("#2a1418"))
		draw_rect(Rect2(bx, 26 + 22, bw * clampf(hp / float(Draft.MATCH_HP), 0.0, 1.0), 18), T.HP)
		draw_string(T.DISPLAY, Vector2(bx + bw + 10, 26 + 38), str(int(hp)), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, T.CREAM)

	## The seconds left: foam sweeps round an ink disc, a slate disc and the number inside.
	func _clock_ring(c: Vector2) -> void:
		var left := shop._clock_left
		var frac := clampf(left / maxf(shop._clock_max, 1.0), 0.0, 1.0)
		draw_circle(c, 31.0, T.INK)
		if frac > 0.0:
			var pts := PackedVector2Array([c])
			var steps := 48
			for s in steps + 1:
				var a := -PI * 0.5 + TAU * frac * s / steps
				pts.append(c + Vector2.from_angle(a) * 31.0)
			draw_colored_polygon(pts, T.FOAM)
		draw_circle(c, 24.0, T.SLATE)
		draw_string(T.DISPLAY, Vector2(c.x - 31, c.y + 8), str(ceili(left)), HORIZONTAL_ALIGNMENT_CENTER, 62, 22, T.CREAM)

## "Your build": one chip per owned item, with the one just bought popping in.
class BuildPlate extends Control:
	var _chips: Array = []   ## [id, level, new]
	var _t := 1.0

	func set_build(build: Dictionary, new_id: String) -> void:
		_chips.clear()
		for id: String in build:
			_chips.append([id, int(build[id]), id == new_id])
		if _chips.is_empty():
			_chips.append([Draft.HOOK, 1, false])
		if new_id != "":
			_t = 0.0
		_layout()

	func _chip_w(id: String) -> float:
		return 8.0 + 24.0 + T.TEXT_600.get_string_size(Draft.title(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 8.0 + T.DISPLAY.get_string_size("Lv 3", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10.0

	func _layout() -> void:
		var avail := 850.0 - 32.0 - 100.0
		var x := 0.0
		var rows_n := 1
		for c in _chips:
			var w := _chip_w(c[0])
			if x + w > avail and x > 0.0:
				x = 0.0
				rows_n += 1
			x += w + 10.0
		var h := 12.0 + rows_n * 34.0 + (rows_n - 1) * 10.0 + 16.0
		size = Vector2(850, h)
		position = Vector2(40, 720.0 - 28.0 - h)
		queue_redraw()

	func _process(delta: float) -> void:
		if _t < 1.0:
			_t = minf(_t + delta / 0.35, 1.0)
			queue_redraw()

	func _draw() -> void:
		CU.draw_plate(self, Rect2(Vector2.ZERO, size))
		var x0 := 16.0 + 100.0
		var avail := size.x - 16.0
		draw_string(T.DISPLAY, Vector2(16, 12 + 24), "Your build", HORIZONTAL_ALIGNMENT_LEFT, 100, 18, T.MUTED)
		var x := x0
		var y := 12.0
		for c in _chips:
			var id: String = c[0]
			var w := _chip_w(id)
			if x + w > avail and x > x0:
				x = x0
				y += 44.0
			var kc := Draft.color(id)
			var r := Rect2(x, y, w, 34)
			var s := 1.0
			if c[2]:
				s = lerpf(0.6, 1.0, DraftShop.ShopCard.back(_t))
			draw_set_transform(r.get_center(), 0.0, Vector2(s, s))
			var l := Rect2(-r.size * 0.5, r.size)
			draw_rect(l, T.INK)
			draw_rect(l.grow(-3), T.DEEP)
			draw_rect(Rect2(l.position.x + 3, l.end.y - 7, l.size.x - 6, 4), kc)
			var ic := DraftShop.item_icon(id)
			var ix := l.position.x + 10
			if ic:
				draw_texture_rect(ic, Rect2(ix, l.position.y + 5, 20, 20), false)
			else:
				draw_string(T.DISPLAY, Vector2(ix - 2, l.position.y + 22), Draft.short_name(id), HORIZONTAL_ALIGNMENT_CENTER, 24, 13, kc)
			var nx := l.position.x + 8 + 24
			draw_string(T.TEXT_600, Vector2(nx, l.position.y + 22), Draft.title(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, T.CREAM)
			draw_string(T.DISPLAY, Vector2(nx + T.TEXT_600.get_string_size(Draft.title(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 8, l.position.y + 22), "Lv %d" % c[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, kc)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			x += w + 10.0

## One offer: kind header, art, name, level pips, text and the gold price. Draws itself so the hover lift moves it whole.
class ShopCard extends Button:
	signal lock_pressed
	var kc := Color.WHITE
	var kind_name := ""
	var item_name := ""
	var art: Texture2D
	var glyph_text := ""
	var pips := 0
	var pips_on := 0
	var lv_text := ""
	var body := ""
	var price := -1       ## gold; -2 = a reward card ("Take")
	var poor := false
	var locked := false
	var can_lock := false
	var sold := false
	var _hover := 0.0
	var _in := 1.0         ## 0..1 deal-in
	var _in_delay := 0.0
	var _fly := -1.0
	var _shake := -1.0
	var _tw: Tween
	var _lock_btn: Button

	static func back(x: float) -> float:
		var c1 := 1.70158
		var c3 := c1 + 1.0
		return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)

	func _ready() -> void:
		focus_mode = Control.FOCUS_ALL
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, empty)
		pivot_offset = size * 0.5
		mouse_entered.connect(_set_hover.bind(1.0))
		mouse_exited.connect(_set_hover.bind(0.0))
		focus_entered.connect(_set_hover.bind(1.0))
		focus_exited.connect(_set_hover.bind(0.0))
		if can_lock:
			_lock_btn = Button.new()
			_lock_btn.flat = true
			_lock_btn.focus_mode = Control.FOCUS_NONE
			_lock_btn.size = Vector2(30, 30)
			_lock_btn.position = Vector2(size.x - 38, 4)
			_lock_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			_lock_btn.tooltip_text = "Keep this offer through rerolls and later shops"
			var empty2 := StyleBoxEmpty.new()
			for st in ["normal", "hover", "pressed", "focus", "disabled"]:
				_lock_btn.add_theme_stylebox_override(st, empty2)
			_lock_btn.pressed.connect(func() -> void: lock_pressed.emit())
			_lock_btn.draw.connect(_draw_lock)
			add_child(_lock_btn)
		set_process(true)

	func _set_hover(to: float) -> void:
		if disabled and to > 0.0:
			return
		if _tw:
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "_hover", to, 0.12)
		if to > 0.0:
			UiTone.hover()

	func play_in(delay: float) -> void:
		_in = 0.0
		_in_delay = delay

	func fly() -> void:
		_fly = 0.0

	func shake() -> void:
		_shake = 0.0

	func _process(delta: float) -> void:
		if _in < 1.0:
			if _in_delay > 0.0:
				_in_delay -= delta
			else:
				_in = minf(_in + delta / 0.3, 1.0)
		if _fly >= 0.0:
			_fly = minf(_fly + delta / 0.35, 1.0)
		if _shake >= 0.0:
			_shake += delta / 0.3
			if _shake >= 1.0:
				_shake = -1.0
		queue_redraw()
		if _lock_btn:
			_lock_btn.queue_redraw()

	func _draw_lock() -> void:
		var col := T.GOLD_HI if locked else T.INK
		var c := _lock_btn.size * 0.5
		_lock_btn.draw_rect(Rect2(c.x - 8, c.y - 1, 16, 12), col)
		var sh := Rect2(c.x - 5, c.y - 10, 10, 12)
		_lock_btn.draw_rect(Rect2(sh.position, Vector2(10, 3)), col)
		_lock_btn.draw_rect(Rect2(sh.position, Vector2(3, 12)), col)
		_lock_btn.draw_rect(Rect2(sh.position + Vector2(7, 0), Vector2(3, 12)), col)

	func _draw() -> void:
		if sold:
			return
		var w := size.x
		var h := size.y
		var lift := _hover
		var rot := deg_to_rad(-1.0) * lift
		var dy := -8.0 * lift
		var alpha := 1.0
		var sc := 1.0
		if _in < 1.0:
			var b := back(clampf(_in, 0.0, 1.0)) if _in_delay <= 0.0 else 0.0
			dy += (1.0 - b) * -40.0
			rot += deg_to_rad(4.0) * (1.0 - b)
			alpha = clampf(_in * 3.0, 0.0, 1.0) if _in_delay <= 0.0 else 0.0
		if _fly >= 0.0:
			var k := _fly * _fly
			dy += 260.0 * k
			sc = lerpf(1.0, 0.3, k)
			alpha *= 1.0 - k
		var dx := 0.0
		if _shake >= 0.0:
			dx = sin(_shake * TAU * 3.0) * 8.0 * (1.0 - _shake)
		var centre := Vector2(w, h) * 0.5
		var xf := Transform2D().translated(centre + Vector2(dx, dy)).rotated(rot).scaled(Vector2(sc, sc)).translated(-centre)
		draw_set_transform_matrix(xf)
		modulate.a = alpha
		if _lock_btn:   # the padlock rides with the card: same lift, tilt, scale and shake
			_lock_btn.pivot_offset = _lock_btn.size * 0.5
			_lock_btn.position = xf * Vector2(w - 38.0 + 15.0, 4.0 + 15.0) - _lock_btn.size * 0.5
			_lock_btn.rotation = rot
			_lock_btn.scale = Vector2(sc, sc)
		_paint(w, h)
		draw_set_transform_matrix(Transform2D.IDENTITY)

	func _paint(w: float, h: float) -> void:
		var hov := _hover > 0.5 or has_focus()
		# body: ink frame, slate, a dark ledge along the bottom; gold when locked, the kind colour when hovered
		if locked:
			_ring(Rect2(-3, -3, w + 6, h + 6), 3, T.GOLD)
		elif hov:
			_ring(Rect2(-3, -3, w + 6, h + 6), 3, T.INK)
		draw_rect(Rect2(0, 0, w, h), T.INK)
		draw_rect(Rect2(3, 3, w - 6, h - 6), T.SLATE)
		draw_rect(Rect2(3, h - 11, w - 6, 8), Color(0, 0, 0, 0.3))
		if locked:
			_ring(Rect2(0, 0, w, h), 3, T.GOLD_HI)
		elif hov:
			_ring(Rect2(0, 0, w, h), 3, kc)
		# header
		draw_rect(Rect2(0, 0, w, 36), T.INK)
		draw_rect(Rect2(3, 3, w - 6, 30), kc)
		draw_rect(Rect2(3, 29, w - 6, 4), Color(0, 0, 0, 0.25))
		draw_string(T.DISPLAY, Vector2(14, 25), kind_name, HORIZONTAL_ALIGNMENT_LEFT, w - 60, 18, T.INK)
		# art
		draw_texture_rect(DraftShop.glow(kc), Rect2(0, 36, w, 128), false)
		if art:
			draw_texture_rect(art, Rect2((w - 80) * 0.5, 36 + 24, 80, 80), false)
		else:
			draw_string(T.DISPLAY, Vector2(0, 36 + 78), glyph_text, HORIZONTAL_ALIGNMENT_CENTER, w, 56, kc)
		# name, level pips
		var npx := 24
		var nw := T.DISPLAY.get_string_size(item_name, HORIZONTAL_ALIGNMENT_LEFT, -1, npx).x
		if nw > w - 32.0:
			npx = int(24.0 * (w - 32.0) / nw)
		draw_string(T.DISPLAY, Vector2(16, 164 + 4 + 22), item_name, HORIZONTAL_ALIGNMENT_LEFT, w - 32, npx, T.CREAM)
		var px := 16.0
		for i in pips:
			draw_rect(Rect2(px, 204, 14, 10), kc if i < pips_on else T.INK)
			px += 18.0
		if lv_text != "":
			draw_string(T.TEXT_600, Vector2(px + 4, 214), lv_text, HORIZONTAL_ALIGNMENT_LEFT, w - px - 20, 13, T.MUTED)
		draw_multiline_string(T.TEXT, Vector2(16, 224 + 15), body, HORIZONTAL_ALIGNMENT_LEFT, w - 32, 14, 4, T.CREAM)
		# the price button
		if price != -1:
			var r := Rect2(12, h - 18 - 44, w - 24, 44)
			draw_rect(r, T.INK)
			var inner := r.grow(-3)
			if poor:
				draw_rect(inner, Color("#5a4a44"))
			else:
				draw_rect(Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.46)), T.GOLD_HI)
				draw_rect(Rect2(inner.position.x, inner.position.y + inner.size.y * 0.46, inner.size.x, inner.size.y * 0.54), T.GOLD)
				draw_rect(Rect2(inner.position.x, inner.end.y - 6, inner.size.x, 6), Color("#b47b20"))
			var col := Color("#ffb3a3") if poor else T.INK
			if price == -2:
				draw_string(T.DISPLAY, Vector2(r.position.x, r.position.y + 30), "Take", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, col)
			else:
				var tw := T.DISPLAY.get_string_size(str(price), HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
				var gx := r.position.x + (r.size.x - (24.0 + 8.0 + tw)) * 0.5
				draw_texture_rect(DraftShop.coin(), Rect2(gx, r.position.y + 10, 24, 24), false)
				draw_string(T.DISPLAY, Vector2(gx + 32, r.position.y + 30), str(price), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, col)
		if disabled and price != -1 and not poor:
			draw_rect(Rect2(3, 36, w - 6, h - 39), Color(0, 0, 0, 0.35))

	func _ring(r: Rect2, th: float, col: Color) -> void:
		draw_rect(Rect2(r.position, Vector2(r.size.x, th)), col)
		draw_rect(Rect2(r.position + Vector2(0, r.size.y - th), Vector2(r.size.x, th)), col)
		draw_rect(Rect2(r.position, Vector2(th, r.size.y)), col)
		draw_rect(Rect2(r.position + Vector2(r.size.x - th, 0), Vector2(th, r.size.y)), col)
