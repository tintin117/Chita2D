class_name DraftShop extends Control
## The Draft Rounds shop in the prototype's style (#shop): the arena dimmed behind a header (Match HP, purse, clock), four
## offer cards with their own lock, your backpack (drag to arrange, see BagPlate), Reroll and Ready. Between rounds Ready (or the clock running out)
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
var _bag: BagPlate
var _acts: HBoxContainer
var _reroll_button: ChitaButton
var _ready_button: ChitaButton
var _clock_left := 0.0
var _clock_max := 1.0
var _gold_shown := 0.0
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
	_bag = BagPlate.new()
	_bag.shop_ui = self
	add_child(_bag)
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
	if not Draft.has_room(shop.build, id):
		_cards[i].shake()
		UiTone.no()
		_head.say("No room in your bag: buy a row or sell something")
		return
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
	var x0 := (1280.0 - total) * 0.5 if _rewarding else BagPlate.WIDTH + 40.0 + 20.0
	var w := CARD_W if _rewarding else (1240.0 - x0 - 60.0) / 4.0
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
	_bag.visible = not _rewarding
	_bag.refresh()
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
	c.kind_name = Draft.kind_name(id)
	c.item_name = Draft.title(id)
	c.item_id = id
	c.glyph_text = Draft.short_name(id)
	c.pips = mx
	c.pips_on = level
	c.lv_text = "New" if level == 0 else ("Max level" if level >= mx else "Next: Lv %d" % (level + 1))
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
	c.kind_name = Draft.kind_name(id)
	c.item_name = Draft.title(id)
	c.item_id = id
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

## The bag was rearranged, grown or sold from.
func bag_changed() -> void:
	if live:
		rounds.bought()
	_rebuild(maxi(_cards.find(get_viewport().gui_get_focus_owner() as ShopCard), 0), false)

## The art for an item: a hero's own skill or ult icon; the rest have none and get a glyph (draw_icon).
static func item_icon(id: String) -> Texture2D:
	match Draft.kind(id):
		"s":
			var owner := Hero.owner_of(Draft.key(id))
			var art := owner and (ArenaUi.has_kit_art(owner) or ArenaUi.SKILL_COLUMNS_BY_HERO.has(owner.id))
			return ArenaUi.skill_icon(owner, 1) if art else null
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

## Glyphs (StatusIcons.glyph) for items with no hero icon art.
const GLYPHS := {
	"w:slingshot": "target", "w:firecracker": "bomb", "w:hammer": "hammer", "w:frost_gun": "frost", "w:boomerang": "spin",
	"w:bomb_launcher": "bomb", "w:rocket": "meteor", "w:meteor": "meteor", "w:gatling": "spikes",
	"s:hook": "chain", "s:rebound_shield": "shield", "s:ember_field": "flame", "s:fan_of_knives": "sword",
	"s:lightning_bolt": "bolt", "s:keel_slam": "splash", "s:wild_orb": "eye", "s:shadow_rush": "parry",
	"s:arrow_rain": "spikes", "s:rift_bolt": "crack",
	"p:kindling": "flame", "p:vampire": "heart", "p:static": "bolt", "p:glass": "crack", "p:trampler": "stone",
	"p:hellwalker": "flame", "p:tide": "splash", "p:bulwark": "shield", "p:devils_eye": "eye", "p:stalk": "cloud",
	"x:hp": "heart", "x:power": "sword", "x:swift": "spin", "x:haste": "hourglass", "x:armor": "iron", "x:banner": "halo",
	"u:meteor": "meteor", "u:judgement": "halo", "u:smoke": "cloud", "u:storm": "bolt", "u:blade_ring": "spin",
	"u:ebb": "splash", "u:fault": "crack", "u:stillwake": "hourglass", "u:dark": "skull", "u:angel": "heart",
}
## The colour of the links a support item draws to what it boosts.
const LINK_COLORS := {"power": Color("#ff9a5f"), "haste": Color("#46e2c6")}
## Each gift (Draft.GIFTS) as a badge: [glyph, colour, short name].
const GIFT_LOOK := {
	"refund": ["chain", Color("#d8c08a"), "Refund"], "shield": ["shield", Color("#8fd0ff"), "Shield"],
	"burn": ["flame", Color("#ff7a2f"), "Burn"], "echo": ["spin", Color("#b48cff"), "Echo"],
	"cd": ["hourglass", Color("#46e2c6"), "-20% cd"], "dmg": ["sword", Color("#ff9a5f"), "+30% dmg"],
	"level": ["up", Color("#f0b545"), "+1 Lv"], "haste": ["bolt", Color("#9fdc6f"), "Haste"],
	"volley": ["spikes", Color("#ffd266"), "Volley"], "heal": ["heart", Color("#ff5864"), "Heal"],
}

## An item's picture in `rect`: the hero's icon art where there is some, else a glyph on a dark coin in its kind colour.
static func draw_icon(ci: CanvasItem, id: String, rect: Rect2, alpha := 1.0) -> void:
	var tex := item_icon(id)
	if tex:
		ci.draw_texture_rect(tex, rect, false, Color(1, 1, 1, alpha))
		return
	var kc := Draft.color(id)
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5
	ci.draw_circle(c, r, Color(0.04, 0.07, 0.09, 0.92 * alpha))
	ci.draw_arc(c, r - 1.0, 0.0, TAU, 28, Color(kc, alpha), maxf(r * 0.1, 1.5))
	StatusIcons.glyph(ci, GLYPHS.get(id, "check"), c, r * 0.62, Color(kc.lightened(0.35), alpha))

## An item's shape at rotation 0 as little cells, with its star cells, centred in `rect`.
static func draw_shape(ci: CanvasItem, id: String, rect: Rect2, cell: float, alpha := 1.0) -> void:
	var cs := Draft.cells(id, Vector3i(0, 0, 0))
	var st := Draft.stars(id, Vector3i(0, 0, 0))
	var lo := Vector2i(99, 99)
	var hi := Vector2i(-99, -99)
	for c in cs + st:
		lo = lo.min(c)
		hi = hi.max(c + Vector2i.ONE)
	var o := rect.get_center() - Vector2(hi - lo) * cell * 0.5 - Vector2(lo) * cell
	var kc := Draft.color(id)
	for c in cs:
		var r := Rect2(o + Vector2(c) * cell, Vector2(cell, cell))
		ci.draw_rect(r, Color(T.INK, alpha))
		ci.draw_rect(r.grow(-2), Color(kc, 0.85 * alpha))
	for c in st:
		var r := Rect2(o + Vector2(c) * cell, Vector2(cell, cell))
		ci.draw_rect(r.grow(-2), Color(T.GOLD, 0.15 * alpha))
		StatusIcons.glyph(ci, "stun", r.get_center(), cell * 0.32, Color(T.GOLD, alpha))

## Your backpack: two hand slots (LMB, RMB) over the grid. Drag an item to move it (onto a full hand: they trade places),
## right click (or R while dragging) to rotate, drop it on Sell to sell it. Support items draw links to what they boost;
## boosted items wear badges; hovering an item lights up everything it is linked to.
## ponytail: mouse only; keyboard / gamepad packing when the bag stays past the prototype.
class BagPlate extends Control:
	const CELL := 50.0
	const PAD := 16.0
	const TOP := 42.0
	const HAND_GAP := 14.0
	const WIDTH := PAD * 2.0 + CELL * Draft.BAG_COLS
	var shop_ui: DraftShop
	var _drag := ""             ## the item being dragged, "" = none
	var _drag_rot := 0
	var _grab := Vector2i.ZERO  ## the cell of the item the mouse holds, relative to its top-left
	var _hover := ""
	var _mouse := Vector2(-99, -99)   ## from this control's own input events
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		position = Vector2(40, 120)
		mouse_exited.connect(func() -> void:
			_hover = ""
			queue_redraw())

	func _process(delta: float) -> void:
		_t += delta
		if _hover != "" or _drag != "":
			queue_redraw()

	func _shop() -> Draft.Shop:
		return shop_ui.rounds.shop

	func refresh() -> void:
		size = Vector2(WIDTH, _row_rect().end.y + PAD)
		queue_redraw()

	func _hand_rect(hand: int) -> Rect2:
		var cols: Array = Draft.HAND_COLS[hand]
		return Rect2(PAD + cols[0] * CELL, TOP, cols.size() * CELL, CELL)

	func _grid_rect() -> Rect2:
		return Rect2(PAD, TOP + CELL + HAND_GAP, CELL * Draft.BAG_COLS, CELL * Draft.rows_of(_shop().build))

	func _cell_rect(c: Vector2i) -> Rect2:
		return Rect2(_grid_rect().position + Vector2(c) * CELL, Vector2(CELL, CELL))

	func _info_y() -> float:
		return _grid_rect().end.y + 12.0

	func _row_rect() -> Rect2:
		return Rect2(PAD, _info_y() + 62.0, (WIDTH - PAD * 2.0 - 8.0) * 0.5, 40)

	func _sell_rect() -> Rect2:
		var r := _row_rect()
		return Rect2(r.end.x + 8.0, r.position.y, r.size.x, r.size.y)

	func _cell_at(pos: Vector2) -> Vector2i:
		var g := (pos - _grid_rect().position) / CELL
		return Vector2i(floori(g.x), floori(g.y))

	func _hand_at(pos: Vector2) -> int:
		for hand in 2:
			if _hand_rect(hand).grow(4).has_point(pos):
				return hand
		return -1

	## The item under `pos`: in a hand or in the grid.
	func _item_at(pos: Vector2) -> String:
		var hand := _hand_at(pos)
		if hand >= 0:
			return Draft.in_hand(_shop().build, hand)
		return Draft.grid(_shop().build).get(_cell_at(pos), "")

	func _locked() -> bool:
		return shop_ui._done or shop_ui._busy

	func _gui_input(event: InputEvent) -> void:
		var b := _shop().build
		if event is InputEventMouse:
			_mouse = event.position
		if event is InputEventMouseMotion:
			_hover = _item_at(event.position)
			queue_redraw()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if _row_rect().has_point(event.position):
				_buy_row()
				return
			var id := _item_at(event.position)
			if id != "" and not _locked():
				_drag = id
				var at := Draft.at_of(b, id)
				_drag_rot = 0 if Draft.is_hand(at) else at.z
				_grab = Vector2i.ZERO if Draft.is_hand(at) else _cell_at(event.position) - Vector2i(at.x, at.y)
				UiTone.click()
			accept_event()
		elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _drag != "":
			_drop(event.position)
			accept_event()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_rotate(event.position)
			accept_event()
		elif event is InputEventKey and event.pressed and event.keycode == KEY_R and _drag != "":
			_rotate(_mouse)
			accept_event()

	## While dragging: turns the held item. Otherwise turns the grid item under the mouse in place, if it still fits.
	func _rotate(pos: Vector2) -> void:
		if _drag != "":
			_drag_rot = (_drag_rot + 1) % 4
			_grab = Vector2i.ZERO   # the turned item hangs from the mouse by its top-left cell
			queue_redraw()
			return
		var id: String = Draft.grid(_shop().build).get(_cell_at(pos), "")
		if id == "" or _locked():
			return
		var at := Draft.at_of(_shop().build, id)
		if _shop().move(id, Vector3i(at.x, at.y, (at.z + 1) % 4)):
			UiTone.click()
			shop_ui.bag_changed()
		else:
			UiTone.no()

	## Where the dragged item would land at `pos`: a hand spot, or a grid spot.
	func _target(pos: Vector2) -> Vector3i:
		var hand := _hand_at(pos)
		if hand >= 0:
			return Draft.hand_spot(hand)
		var cell := _cell_at(pos) - _grab
		return Vector3i(cell.x, cell.y, _drag_rot)

	func _drop(pos: Vector2) -> void:
		var id := _drag
		_drag = ""
		var shop := _shop()
		if _sell_rect().has_point(pos):
			var back := shop.refund(id)
			if shop.sell(id):
				Sfx.play("coin")
				shop_ui._head.floater("+%d" % back)
				shop_ui.bag_changed()
			return
		var at := _target(pos)
		if at == Draft.at_of(shop.build, id):
			queue_redraw()
			return
		var held := Draft.in_hand(shop.build, at.x) if Draft.is_hand(at) else ""
		var ok := shop.swap(id, held) if held != "" and held != id else shop.move(id, at)
		if ok:
			Sfx.play("pickup")
			shop_ui.bag_changed()
		else:
			UiTone.no()
			if Draft.is_hand(at) and Draft.kind(id) not in ["w", "s"]:
				shop_ui._head.say("Only weapons and skills go in a hand")
		queue_redraw()

	func _buy_row() -> void:
		var c := _shop().row_cost()
		if c < 0 or _locked():
			return
		if not _shop().buy_row():
			UiTone.no()
			shop_ui._head.say("Need %d more gold" % (c - _shop().gold))
			return
		Sfx.play("coin")
		shop_ui._head.floater("-%d" % c)
		shop_ui.bag_changed()

	## The items `id` is linked to: star links, what a support boosts, or the supports boosting a weapon or skill.
	func _links(b: Dictionary, id: String) -> Array[String]:
		var out: Array[String] = []
		if id == "":
			return out
		out.append_array(Draft.linked(b, id))
		for other in Draft.items(b):
			if other == id or Draft.at_of(b, other).x < 0:
				continue
			var pair := [id, other] if Draft.kind(other) in ["w", "s"] else [other, id]
			var support: String = pair[0]
			var target: String = pair[1]
			if Draft.kind(support) != "x" or Draft.kind(target) not in ["w", "s"]:
				continue
			var stat: Dictionary = Draft.STATS[Draft.key(support)]
			if other in out:
				continue
			if stat.has("near") and support in Draft.neighbours(b, target):
				out.append(other)
			elif stat.has("row") and _in_row_of(b, support, target):
				out.append(other)
		return out

	func _in_row_of(b: Dictionary, banner: String, target: String) -> bool:
		var at := Draft.at_of(b, target)
		if Draft.is_hand(at):
			return false
		var rows := Draft.cells(banner, Draft.at_of(b, banner)).map(func(c: Vector2i) -> int: return c.y)
		return Draft.cells(target, at).any(func(c: Vector2i) -> bool: return c.y in rows)

	## The hover line: what the item is and what the bag does to it.
	func _about(id: String) -> String:
		var b := _shop().build
		var line := "%s  Lv %d" % [Draft.title(id), Draft.level_of(b, id)]
		if Draft.kind(id) not in ["w", "s"]:
			return line + "\n" + Draft.describe(id)
		var hand := "LMB" if Draft.in_hand(b, 0) == id else ("RMB" if Draft.in_hand(b, 1) == id else "fires by itself")
		var bits: PackedStringArray = []
		for gift in Draft.gifts_to(b, id):
			bits.append(GIFT_LOOK[gift][2])
		for m in _support_marks(b, id):
			bits.append(m[2])
		var gets := ("Gets: " + ", ".join(bits)) if not bits.is_empty() else "Gets nothing yet: aim a star at it"
		var gives: String = GIFT_LOOK[Draft.GIFTS[id]][2] if Draft.GIFTS.has(id) else "-"
		return "%s  [%s]\n%s\nGives its links: %s" % [line, hand, gets, gives]

	func _draw() -> void:
		var b := _shop().build
		CU.draw_plate(self, Rect2(Vector2.ZERO, size))
		draw_string(T.DISPLAY, Vector2(PAD, 30), "Backpack", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, T.MUTED)
		draw_string(T.TEXT_600, Vector2(0, 30), "right click: rotate", HORIZONTAL_ALIGNMENT_RIGHT, size.x - PAD, 12, T.MUTED)
		var at_all: Dictionary = Draft.bag_of(b).at
		var lit: Array[String] = []   # the hovered item and everything linked to it
		if _hover != "" and _drag == "":
			lit = _links(b, _hover)
			lit.append(_hover)
		# War Banner rows: a gold band behind the row
		for id: String in at_all:
			if Draft.kind(id) == "x" and Draft.STATS[Draft.key(id)].has("row") and not Draft.is_hand(at_all[id]) and id != _drag:
				for c in Draft.cells(id, at_all[id]):
					var row := Rect2(_grid_rect().position.x, _cell_rect(c).position.y, _grid_rect().size.x, CELL)
					draw_rect(row.grow(-1), Color(T.GOLD, 0.22 if id not in lit else 0.4))
		for y in Draft.rows_of(b):
			for x in Draft.BAG_COLS:
				var r := _cell_rect(Vector2i(x, y)).grow(-2)
				draw_rect(r, Color(T.INK, 0.8))
				draw_rect(r.grow(-2), Color(T.DEEP, 0.85))
		# the hand slots, with ticks down to the cells they touch
		for hand in 2:
			var hr := _hand_rect(hand).grow(-2)
			draw_rect(hr, T.INK)
			draw_rect(hr.grow(-2), Color(T.GOLD, 0.14))
			for x: int in Draft.HAND_COLS[hand]:
				var cr := _cell_rect(Vector2i(x, 0))
				draw_rect(Rect2(cr.get_center().x - 1, hr.end.y, 2, HAND_GAP + 2), Color(T.GOLD, 0.35))
			if Draft.in_hand(b, hand) == "" or Draft.in_hand(b, hand) == _drag:
				draw_string(T.DISPLAY, hr.position + Vector2(0, 32), ["LMB  (Bonk)", "RMB  (Hook)"][hand], HORIZONTAL_ALIGNMENT_CENTER, hr.size.x, 14, Color(T.GOLD, 0.6))
		for id: String in at_all:
			if id == _drag or not b.has(id):
				continue
			if Draft.is_hand(at_all[id]):
				_draw_hand_item(b, id, at_all[id].x, 1.0, id in lit)
			else:
				_draw_item(b, id, at_all[id], 1.0, id in lit)
		_draw_links(b, at_all)
		_draw_stars(b, at_all)
		_draw_link_lines(b)
		for id: String in at_all:
			if id != _drag and Draft.kind(id) in ["w", "s"]:
				_draw_badges(b, id, at_all[id])
		for hand in 2:
			if Draft.in_hand(b, hand) != "" and Draft.in_hand(b, hand) != _drag:
				var hr := _hand_rect(hand)
				draw_string(T.DISPLAY, Vector2(hr.position.x, hr.end.y - 7), ["LMB", "RMB"][hand], HORIZONTAL_ALIGNMENT_RIGHT, hr.size.x - 7, 11, T.GOLD)
		if _drag != "":
			var at := _target(_mouse)
			var ok := Draft.fits(b, _drag, at) or (Draft.is_hand(at) and Draft.kind(_drag) in ["w", "s"])
			if Draft.is_hand(at):
				draw_rect(_hand_rect(at.x).grow(-3), Color(T.LIME if ok else T.CORAL, 0.35))
				_draw_hand_item(b, _drag, at.x, 0.75, false)
			else:
				for c in Draft.cells(_drag, at):
					draw_rect(_cell_rect(c).grow(-3), Color(T.LIME if ok else T.CORAL, 0.35))
				_draw_item(b, _drag, at, 0.75, false)
		var info := _about(_drag if _drag != "" else _hover) if (_drag != "" or _hover != "") \
			else "Hands are cast by you; the grid fires\nby itself. Aim stars at other skills:\nlinked items trade their gifts."
		var lines := info.split("\n")
		for i in lines.size():
			draw_string(T.TEXT_600, Vector2(PAD, _info_y() + 14 + i * 18), lines[i], HORIZONTAL_ALIGNMENT_LEFT, size.x - PAD * 2.0, 13, T.CREAM if i == 0 else T.MUTED)
		var rr := _row_rect()
		var c := _shop().row_cost()
		draw_rect(rr, T.INK)
		draw_rect(rr.grow(-2), T.SEA if c >= 0 and _shop().gold >= c else T.SLATE)
		draw_string(T.DISPLAY, rr.position + Vector2(0, 26), ("+ Row  %d" % c) if c >= 0 else "Max size", HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, 15, T.GOLD if c >= 0 else T.MUTED)
		var sr := _sell_rect()
		var over_sell := _drag != "" and sr.has_point(_mouse)
		draw_rect(sr, T.INK)
		draw_rect(sr.grow(-2), Color(T.CORAL, 0.45 if over_sell else 0.18))
		var sell_text := ("Sell  +%d" % _shop().refund(_drag)) if _drag != "" else "Drop to sell"
		draw_string(T.DISPLAY, sr.position + Vector2(0, 26), sell_text, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 15, T.CREAM)

	## A bright bar across every edge a Whetstone or Battery shares with a weapon or skill (a hand counts through its ticks).
	func _draw_links(b: Dictionary, at_all: Dictionary) -> void:
		var taken := Draft.grid(b)
		var pulse := 0.75 + 0.25 * sin(_t * 5.0)
		for id: String in at_all:
			if id == _drag or Draft.kind(id) != "x" or Draft.is_hand(at_all[id]) or not LINK_COLORS.has(Draft.key(id)):
				continue
			var col: Color = LINK_COLORS[Draft.key(id)]
			for c in Draft.cells(id, at_all[id]):
				for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var n: String = taken.get(c + d, "")
					if n == "" or n == _drag or Draft.kind(n) not in ["w", "s"]:
						continue
					var mid := _cell_rect(c).get_center() + Vector2(d) * CELL * 0.5
					var bar := Vector2(6, 22) if d.x != 0 else Vector2(22, 6)
					draw_rect(Rect2(mid - bar * 0.5, bar).grow(1), T.INK)
					draw_rect(Rect2(mid - bar * 0.5, bar), Color(col, pulse))
				for hand in 2:
					var held := Draft.in_hand(b, hand)
					if c.y == 0 and c.x in Draft.HAND_COLS[hand] and held != "" and held != _drag:
						var x := _cell_rect(c).get_center().x
						var y0 := _hand_rect(hand).end.y - 2
						draw_rect(Rect2(x - 4, y0, 8, HAND_GAP + 6).grow(1), T.INK)
						draw_rect(Rect2(x - 4, y0, 8, HAND_GAP + 6), Color(col, pulse))

	## Support boosts on weapon or skill `id`: [glyph, colour, name] for each touching Whetstone / Battery and Banner row.
	func _support_marks(b: Dictionary, id: String) -> Array:
		var out := []
		for n in Draft.neighbours(b, id):
			if Draft.kind(n) == "x" and LINK_COLORS.has(Draft.key(n)):
				out.append(["sword", LINK_COLORS["power"], "+20% dmg"] if Draft.key(n) == "power" else ["hourglass", LINK_COLORS["haste"], "-12% cd"])
		for n in Draft.items(b):
			if Draft.key(n) == "banner" and Draft.kind(n) == "x" and Draft.at_of(b, n).x >= 0 and _in_row_of(b, n, id):
				out.append(["up", T.GOLD, "+1 Lv (Banner)"])
		return out

	## Little coins on a weapon or skill: one per gift it gets from a link, then one per support boost.
	func _draw_badges(b: Dictionary, id: String, at: Vector3i) -> void:
		var marks := []
		for gift in Draft.gifts_to(b, id):
			marks.append(GIFT_LOOK[gift])
		marks.append_array(_support_marks(b, id))
		var box := _hand_rect(at.x) if Draft.is_hand(at) else _cell_rect(_first(Draft.cells(id, at)))
		for i in mini(marks.size(), 4):
			var c := Vector2(box.end.x - 9.0 - (i % 3) * 13.0, box.position.y + 9.0 + (i / 3) * 13.0)
			draw_circle(c, 6.5, T.INK)
			draw_circle(c, 5.5, Color(marks[i][1], 0.3))
			StatusIcons.glyph(self, marks[i][0], c, 4.0, marks[i][1])

	## Every star of every grid weapon or skill: gold and bright where it links, faint where it waits.
	func _draw_stars(b: Dictionary, at_all: Dictionary) -> void:
		var taken := Draft.grid(b)
		var rows := Draft.rows_of(b)
		for id: String in at_all:
			if id == _drag or Draft.is_hand(at_all[id]):
				continue
			for star in Draft.stars(id, at_all[id]):
				var pos: Vector2
				if star.y == -1 and star.x >= 0 and star.x < Draft.BAG_COLS:
					pos = Vector2(_cell_rect(Vector2i(star.x, 0)).get_center().x, _grid_rect().position.y - HAND_GAP * 0.5)
				elif star.x >= 0 and star.y >= 0 and star.x < Draft.BAG_COLS and star.y < rows:
					pos = _cell_rect(star).get_center() + (Vector2(0, 12) if taken.has(star) else Vector2.ZERO)
				else:
					continue
				var n := Draft.at_star(b, taken, star)
				var on := n != "" and n != id and Draft.kind(n) in ["w", "s"]
				if on:
					draw_circle(pos, 8.0, Color(T.INK, 0.9))
				StatusIcons.glyph(self, "stun", pos, 6.0 if on else 4.5, Color(T.GOLD, 1.0 if on else 0.35))

	## Lines from the hovered item to each item it has a star link with.
	func _draw_link_lines(b: Dictionary) -> void:
		if _hover == "" or _drag != "":
			return
		var from := _anchor(b, _hover)
		for n in Draft.linked(b, _hover):
			var to := _anchor(b, n)
			draw_line(from, to, T.INK, 6.0)
			draw_line(from, to, T.GOLD, 3.0)

	func _anchor(b: Dictionary, id: String) -> Vector2:
		var at := Draft.at_of(b, id)
		return _hand_rect(at.x).get_center() if Draft.is_hand(at) else _cell_rect(_first(Draft.cells(id, at))).get_center()

	static func _first(cs: Array[Vector2i]) -> Vector2i:
		var first := cs[0]
		for c in cs:
			if c.y < first.y or (c.y == first.y and c.x < first.x):
				first = c
		return first

	## One grid item: its cells joined into one block in its kind colour, the icon and level pips on its first cell.
	func _draw_item(b: Dictionary, id: String, at: Vector3i, alpha: float, lit: bool) -> void:
		var kc := Draft.color(id)
		var fill := Color(kc.darkened(0.6), alpha)
		var cs := Draft.cells(id, at)
		for c in cs:
			var r := _cell_rect(c).grow(-3)
			draw_rect(r, fill)
			if c + Vector2i.RIGHT in cs:   # bridge the gap to the next cell of the same item
				draw_rect(Rect2(r.end.x - 1, r.position.y, 8, r.size.y), fill)
			if c + Vector2i.DOWN in cs:
				draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 8), fill)
			if c + Vector2i.RIGHT in cs and c + Vector2i.DOWN in cs and c + Vector2i.ONE in cs:   # the middle of a 2x2
				draw_rect(Rect2(r.end - Vector2.ONE, Vector2(8, 8)), fill)
		var edge := Color(Color.WHITE if lit else kc, alpha * (1.0 if lit else 0.75))
		var w := 3.0 if lit else 2.0
		for c in cs:   # the item's outline only, so touching items stay apart
			var r := _cell_rect(c).grow(-3)
			if c + Vector2i.LEFT not in cs:
				draw_rect(Rect2(r.position, Vector2(w, r.size.y)), edge)
			if c + Vector2i.RIGHT not in cs:
				draw_rect(Rect2(r.end.x - w, r.position.y, w, r.size.y), edge)
			if c + Vector2i.UP not in cs:
				draw_rect(Rect2(r.position, Vector2(r.size.x, w)), edge)
			if c + Vector2i.DOWN not in cs:
				draw_rect(Rect2(r.position.x, r.end.y - w, r.size.x, w), edge)
		var r0 := _cell_rect(_first(cs)).grow(-3)
		DraftShop.draw_icon(self, id, Rect2(r0.position + Vector2(8, 5), Vector2(28, 28)), alpha)
		for k in Draft.level_of(b, id):
			draw_rect(Rect2(r0.position + Vector2(5 + k * 7.0, r0.size.y - 7.0), Vector2(5, 3)), Color(T.GOLD, alpha))

	## A weapon or skill in a hand slot: icon, name, level pips.
	func _draw_hand_item(b: Dictionary, id: String, hand: int, alpha: float, lit: bool) -> void:
		var kc := Draft.color(id)
		var r := _hand_rect(hand).grow(-3)
		draw_rect(r, Color(kc.darkened(0.6), alpha))
		var w := 3.0 if lit else 2.0
		draw_rect(r, Color(Color.WHITE if lit else kc, alpha * (1.0 if lit else 0.8)), false, w)
		DraftShop.draw_icon(self, id, Rect2(r.position + Vector2(6, 9), Vector2(28, 28)), alpha)
		draw_string(T.TEXT_600, r.position + Vector2(38, 24), Draft.title(id), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 42, 12, Color(T.CREAM, alpha))
		for k in Draft.level_of(b, id):
			draw_rect(Rect2(r.position + Vector2(38 + k * 7.0, 32), Vector2(5, 3)), Color(T.GOLD, alpha))

## One offer: kind header, art, name, level pips, text and the gold price. Draws itself so the hover lift moves it whole.
class ShopCard extends Button:
	signal lock_pressed
	var kc := Color.WHITE
	var kind_name := ""
	var item_name := ""
	var art: Texture2D
	var glyph_text := ""
	var item_id := ""     ## a Draft item: its icon and its bag shape are drawn in the art band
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
		if item_id != "":   # the icon on the left, the cells it takes in the bag on the right
			DraftShop.draw_icon(self, item_id, Rect2(w * 0.3 - 36, 36 + 24, 72, 72))
			var cells: int = Draft.SHAPES[Draft.kind(item_id)].size()
			DraftShop.draw_shape(self, item_id, Rect2(w * 0.5, 36 + 14, w * 0.45, 86), 18.0)
			draw_string(T.TEXT_600, Vector2(w * 0.5, 36 + 118), "%d cell%s" % [cells, "" if cells == 1 else "s"], HORIZONTAL_ALIGNMENT_CENTER, w * 0.45, 12, T.MUTED)
			var hits := Draft.grunt_hits(item_id, pips_on)   # what the next level buys, in hits
			if hits != "":
				draw_string(T.TEXT_600, Vector2(12, 36 + 118), hits, HORIZONTAL_ALIGNMENT_LEFT, w * 0.5, 12, T.GOLD)
		elif art:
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
		var gift: String = Draft.GIFTS.get(item_id, "")
		if gift != "":   # what it gives the items its stars link to
			var look: Array = DraftShop.GIFT_LOOK[gift]
			StatusIcons.glyph(self, look[0], Vector2(22, 232), 6.0, look[1])
			draw_multiline_string(T.TEXT_600, Vector2(34, 237), Draft.GIFT_TEXT[gift], HORIZONTAL_ALIGNMENT_LEFT, w - 50, 12, 2, look[1])
		draw_multiline_string(T.TEXT, Vector2(16, (253.0 if gift != "" else 224.0) + 15), body, HORIZONTAL_ALIGNMENT_LEFT, w - 32, 14, 2 if gift != "" else 4, T.CREAM)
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
