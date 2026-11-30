class_name DraftShop extends Control
## The Draft Rounds shop: four offers, each with its own lock, and reroll. Between rounds it has Ready (which, like the clock running out,
## sends the build to the host) and, after a fight, first asks for the big reward. In a creep round ("live") it opens over
## the running game: the hero stands still while it is up, and every purchase counts at once. It only edits
## DraftRounds.shop.

const CARD := Vector2(206, 216)
const UPGRADE := {"w": "+35% damage, 10% faster.", "s": "+35% damage, 10% shorter cooldown.",
	"u": "Stronger, and charges 15% faster."}

var rounds: DraftRounds
var live := false      ## opened during a creep round
var _shade: CanvasItem
var _heading := ""
var _income := 0
var _done := false
var _box: VBoxContainer
var _clock: Label
var _lock_buttons: Array[Button] = []
var _reroll_button: Button

func _ready() -> void:
	theme = ArenaUi.THEME
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	ArenaUi.scrim(self, 0.6)
	_shade = get_child(0)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.offset_bottom = -96   # the hero panel stays readable under the shop
	add_child(center)
	var panel := ArenaUi.OrnatePanel.new(false)
	center.add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	panel.add_child(_box)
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
	visible = true
	_shade.visible = not live
	_rebuild(0)

func close() -> void:
	visible = false

## Gold changed under an open shop (a creep died): redraw, keeping the focus.
func refresh() -> void:
	if visible:
		_rebuild(maxi(ArenaUi.focusable(_box).find(get_viewport().gui_get_focus_owner()), 0))

func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(_clock):
		return
	var left: float = rounds.arena._time_left
	_clock.text = ("Round ends in %d" if live else "Next round in %d") % ceili(left)
	if left <= 0.0 and not _done and not live:
		_ready_up()

func _ready_up() -> void:
	_done = true
	rounds.submit()
	if visible:   # in a solo match the next round starts only after SHOP_MIN: the panel stays, greyed out
		_rebuild(0)

func _buy(i: int) -> void:
	if not _done and rounds.shop.buy(i):
		Sfx.play("coin")
		if live:
			rounds.bought()
		_rebuild(i)

func _reroll() -> void:
	if not _done and rounds.shop.reroll():
		Sfx.play("pickup")
		_rebuild(0)
		ArenaUi.defer_focus(_reroll_button)

func _take(i: int) -> void:
	if rounds.shop.take_reward(i):
		Sfx.play("crown")
		_rebuild(0)

func _lock(i: int) -> void:
	rounds.shop.toggle_lock(i)
	_rebuild(0)
	ArenaUi.defer_focus(_lock_buttons[i])

## Redraws from the shop's state; `focus` is the control (in order) that keeps the keyboard / gamepad focus.
func _rebuild(focus: int) -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var shop := rounds.shop
	_box.add_child(ArenaUi.title(_heading, 28, false))
	if not shop.rewards.is_empty() and not live:
		_add_rewards()
		_take_focus(focus)
		return

	var top := HBoxContainer.new()
	var gold := ArenaUi.heading("%d gold" % shop.gold, 28)
	top.add_child(gold)
	var text := "   Creeps pay gold.  You stand still while shopping." if live \
		else "   +%d this round.  Save for interest: +%d next time." % [_income, Draft.interest(shop.gold)]
	var note := ArenaUi.label(text, 16, ArenaUi.MUTED)
	note.size_flags_horizontal = SIZE_EXPAND_FILL
	note.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(note)
	_clock = ArenaUi.label("", 20, ArenaUi.SUN)
	_clock.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(_clock)
	_box.add_child(top)

	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	_box.add_child(cards)
	for i in shop.offers.size():
		cards.add_child(_card(i))

	var locks := HBoxContainer.new()   # a row of its own, so the cards come first in the focus order
	locks.add_theme_constant_override("separation", 8)
	_box.add_child(locks)
	_lock_buttons.clear()
	for i in shop.offers.size():
		var locked := shop.offers[i] != "" and shop.offers[i] in shop.locked
		var lock := ArenaUi.button("Locked" if locked else "Lock", _lock.bind(i), locked)
		lock.custom_minimum_size.x = CARD.x
		lock.disabled = _done or shop.offers[i] == ""
		lock.tooltip_text = "Keep this offer through rerolls and later shops"
		locks.add_child(lock)
		_lock_buttons.append(lock)

	var owned: PackedStringArray = []
	for id: String in shop.build:
		owned.append("%s %s" % [Draft.title(id), "*".repeat(shop.build[id])])
	var build := ArenaUi.label("Your build:  %s" % (",  ".join(owned) if not owned.is_empty() else "Bonk and Hook"), 16, ArenaUi.GOLD)
	build.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	build.custom_minimum_size = Vector2(CARD.x * 4 + 24, 40)
	_box.add_child(build)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_reroll_button = ArenaUi.button("Reroll  (%d gold)" % Draft.REROLL_COST, _reroll)
	_reroll_button.disabled = _done or not shop.can_reroll()
	actions.add_child(_reroll_button)
	var go := ArenaUi.button("Close  (B)", close, true) if live \
		else ArenaUi.button("Waiting for the others" if _done else "Ready", _ready_up, true)
	go.disabled = _done
	go.size_flags_horizontal = SIZE_EXPAND_FILL
	actions.add_child(go)
	_box.add_child(actions)

	_take_focus(focus)

func _take_focus(focus: int) -> void:
	var controls := ArenaUi.focusable(_box)
	if not controls.is_empty():
		ArenaUi.defer_focus(controls[clampi(focus, 0, controls.size() - 1)])

## The big reward after a fight: three cards, take one.
func _add_rewards() -> void:
	var top := HBoxContainer.new()
	var note := ArenaUi.label("Pick your reward.", 20, ArenaUi.INK)
	note.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(note)
	_clock = ArenaUi.label("", 20, ArenaUi.SUN)
	top.add_child(_clock)
	_box.add_child(top)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	_box.add_child(cards)
	for i in rounds.shop.rewards.size():
		cards.add_child(_reward_card(i))

func _reward_card(i: int) -> Button:
	var reward: Dictionary = rounds.shop.rewards[i]
	var card := ArenaUi.button("", _take.bind(i))
	card.disabled = _done
	var text := _card_text(card)
	var id: String = reward.id
	if id == "":
		text.add_child(_line("Bounty", 14, ArenaUi.GOLD))
		text.add_child(_line("%d gold" % reward.gold, 28, ArenaUi.GOLD))
		return card
	var level := Draft.level_of(rounds.shop.build, id)
	var change := "Lv %d > %d" % [level, level + reward.levels] if level > 0 else "free, Lv %d" % reward.levels
	text.add_child(_line("%s   %s" % [Draft.KIND_NAMES[Draft.kind(id)], change], 14, Draft.color(id)))
	text.add_child(_line(Draft.title(id), 20, ArenaUi.INK))
	_describe(card, text, id)
	return card

func _card(i: int) -> Button:
	var shop := rounds.shop
	var id: String = shop.offers[i]
	var card := ArenaUi.button("", _buy.bind(i))
	card.disabled = _done or not shop.can_buy(i)
	var text := _card_text(card)
	if id == "":
		var sold := ArenaUi.heading("SOLD", 24)
		sold.size_flags_vertical = SIZE_EXPAND_FILL
		sold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sold.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.add_child(sold)
		return card
	var level := Draft.level_of(shop.build, id)
	var kind := Draft.kind(id)
	text.add_child(_line("%s%s" % [Draft.KIND_NAMES[kind], "   Lv %d > %d" % [level, level + 1] if level > 0 else ""], 14, Draft.color(id)))
	text.add_child(_line(Draft.title(id), 20, ArenaUi.INK))
	_describe(card, text, id)
	text.add_child(_line("%d gold" % Draft.cost(id), 18, ArenaUi.GOLD if shop.gold >= Draft.cost(id) else ArenaUi.DANGER))
	return card

## Sizes a card button and gives it the column its lines go in.
func _card_text(card: Button) -> VBoxContainer:
	card.custom_minimum_size = CARD
	card.theme_type_variation = &"CardButton"   # focus is a lit frame, not the gold fill: the card's text stays readable
	var text := VBoxContainer.new()
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	text.offset_left = 12
	text.offset_right = -12
	text.offset_top = 10
	text.offset_bottom = -12
	card.add_child(text)
	return text

func _describe(card: Button, text: VBoxContainer, id: String) -> void:
	var about := Draft.describe(id)
	if Draft.level_of(rounds.shop.build, id) > 0:
		about = UPGRADE.get(Draft.kind(id), about)
	var old := Draft.replaces(rounds.shop.build, id)
	if old != "":
		about = "Swaps out %s.  %s" % [Draft.title(old), about]
	var body := _line(about, 14, ArenaUi.MUTED)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.clip_text = true
	body.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	text.add_child(body)
	card.tooltip_text = about   # the long skill texts are cut on the card

func _line(content: String, px: int, color: Color) -> Label:
	var node := ArenaUi.label(content, px, color)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.mouse_filter = MOUSE_FILTER_IGNORE
	return node
