class_name DraftShop extends Control
## The Draft Rounds intermission shop, including reward picks and rune swaps.

const CARD := Vector2(206, 216)

var rounds: DraftRounds
var _heading := ""
var _income := 0
var _done := false
var _box: VBoxContainer
var _clock: Label
var _lock_buttons: Array[Button] = []
var _reroll_button: Button
var _swap_offer := -1
var _pool_popup: PopupPanel
var _pool_list: Label
var _stock_cards := {}

func _ready() -> void:
	theme = ArenaUi.THEME
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	ArenaUi.scrim(self, 0.6)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.offset_bottom = -96   # the hero panel stays readable under the shop
	add_child(center)
	var panel := ArenaUi.OrnatePanel.new(false)
	center.add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	panel.add_child(_box)
	_pool_popup = PopupPanel.new()
	add_child(_pool_popup)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(440, 440)
	_pool_popup.add_child(scroll)
	_pool_list = ArenaUi.label("", 16, ArenaUi.INK)
	scroll.add_child(_pool_list)
	visible = false

func open(heading: String, income: int) -> void:
	_heading = heading
	_income = income
	_done = false
	_swap_offer = -1
	visible = true
	_rebuild(0)

func close() -> void:
	visible = false
	if is_instance_valid(_pool_popup):
		_pool_popup.hide()

func refresh(ready: bool) -> void:
	_done = ready
	if ready and rounds._relic_window:
		close()
	elif visible:
		_rebuild(0)

func refresh_pool() -> void:
	if not visible:
		return
	for card: Button in _stock_cards:
		var id: String = _stock_cards[card][0]
		card.tooltip_text = _stock_cards[card][1] + "\n" + _stock_text(id)
	if _pool_popup.visible:
		_update_pool_list()

func _stock_text(id: String) -> String:
	var counts: Array = rounds.pool_counts.get(id, [])
	if counts.is_empty():
		return ""
	return "%d available · %d reserved · %d equipped" % counts

func _update_pool_list() -> void:
	var lines: PackedStringArray = []
	for id: String in rounds.pool_counts:
		lines.append("%s · %s" % [Draft.title(id), _stock_text(id)])
	_pool_list.text = "\n".join(lines)

func _show_pool() -> void:
	_update_pool_list()
	_pool_popup.popup_centered()

func _process(_delta: float) -> void:
	if visible and is_instance_valid(_clock):
		_clock.text = "Next phase in %d" % ceili(rounds.arena._time_left)

func _ready_up() -> void:
	rounds.request_shop("ready")

func _buy(i: int, swap := "") -> void:
	var shop := rounds.shop
	if _done or not shop.can_buy(i):
		return
	var id := shop.offers[i]
	if swap == "" and Draft.kind(id) == "n" and Draft.runes(shop.build).size() >= Draft.MAX_RUNES:
		_swap_offer = i
		_rebuild(0)
		return
	_swap_offer = -1
	rounds.request_shop("buy", i, id, swap)

func _reroll() -> void:
	rounds.request_shop("reroll")

func _take(i: int) -> void:
	if i >= 0 and i < rounds.shop.rewards.size():
		rounds.request_shop("claim", i, rounds.shop.rewards[i].id)

func _lock(i: int) -> void:
	rounds.request_shop("lock", i, rounds.shop.offers[i])

func _rebuild(focus: int) -> void:
	_stock_cards.clear()
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var shop := rounds.shop
	_box.add_child(ArenaUi.title(_heading, 28, false))
	var map_notice := ArenaUi.label(rounds.next_round_notice(), 17, ArenaUi.SUN)
	map_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(map_notice)
	if not _done and _swap_offer >= 0:
		_add_rune_swap(shop)
		_take_focus(0)
		return
	if rounds._relic_window:
		_add_rewards()
		_take_focus(focus)
		return

	var top := HBoxContainer.new()
	var gold := ArenaUi.heading("%d gold" % shop.gold, 28)
	top.add_child(gold)
	var text := "   +%d gold this round" % _income
	var note := ArenaUi.label(text, 16, ArenaUi.MUTED)
	note.size_flags_horizontal = SIZE_EXPAND_FILL
	note.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(note)
	_clock = ArenaUi.label("", 20, ArenaUi.SUN)
	_clock.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(_clock)
	top.add_child(ArenaUi.button("Shared pool", _show_pool))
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
		lock.tooltip_text = "Keep this offer through rerolls and the next shop"
		locks.add_child(lock)
		_lock_buttons.append(lock)

	var owned: PackedStringArray = []
	for id: String in shop.build:
		owned.append("%s %s" % [Draft.title(id), "*".repeat(shop.build[id])])
	var build := ArenaUi.label("Lv %d  ·  Runes %d/%d  ·  %s\n%s" % [Draft.level_for_round(rounds.round_no + 1),
		Draft.runes(shop.build).size(), Draft.MAX_RUNES, _combo_text(shop.build), ",  ".join(owned) if not owned.is_empty() else "Bonk and Hook"], 16, ArenaUi.GOLD)
	build.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	build.custom_minimum_size = Vector2(CARD.x * 4 + 24, 40)
	_box.add_child(build)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_reroll_button = ArenaUi.button("Reroll  (%d gold)" % Draft.REROLL_COST, _reroll)
	_reroll_button.disabled = _done or not shop.can_reroll()
	actions.add_child(_reroll_button)
	var go := ArenaUi.button("Waiting for the others" if _done else "Ready", _ready_up, true)
	go.disabled = _done
	go.size_flags_horizontal = SIZE_EXPAND_FILL
	actions.add_child(go)
	if not _done and Draft.owned_of_kind(shop.build, "w") != "":
		actions.add_child(ArenaUi.button("Restore Bonk", rounds.request_shop.bind("restore", -1, Draft.BONK)))
	if not _done and Draft.owned_of_kind(shop.build, "s") != "":
		actions.add_child(ArenaUi.button("Restore Hook", rounds.request_shop.bind("restore", -1, Draft.HOOK)))
	_box.add_child(actions)

	_take_focus(focus)

func _combo_text(build: Dictionary) -> String:
	var progress := Draft.rune_progress(build)
	var parts: PackedStringArray = []
	for family: String in Draft.COMBOS:
		var count: int = progress.get(family, 0)
		if count > 0:
			parts.append("%s %d/4%s" % [family, count, " active" if count >= 2 else ""])
	return "  ·  ".join(parts) if not parts.is_empty() else "Family bonuses unlock at 2/4 and 4/4"

func _add_rune_swap(shop: Draft.Shop) -> void:
	var offer := _swap_offer
	var incoming := shop.offers[offer]
	var row := HBoxContainer.new()
	_clock = ArenaUi.label("", 20, ArenaUi.SUN)
	_box.add_child(_clock)
	_box.add_child(ArenaUi.label("Replace a rune with %s" % Draft.title(incoming), 20, Draft.color(incoming)))
	_box.add_child(row)
	for id: String in shop.build:
		if Draft.kind(id) != "n" or id == incoming:
			continue
		var preview := Draft.bought(shop.build, incoming, id)
		var button := ArenaUi.button("%s\n%s" % [Draft.title(id), _combo_text(preview)], _buy.bind(offer, id))
		button.tooltip_text = Draft.describe(id) + "\n" + _combo_changes(shop.build, preview)
		row.add_child(button)
	_box.add_child(ArenaUi.button("Back", func() -> void:
		_swap_offer = -1
		_rebuild(offer)))

func _take_focus(focus: int) -> void:
	var controls := ArenaUi.focusable(_box)
	if not controls.is_empty():
		_focus_after_rebuild.call_deferred(controls[clampi(focus, 0, controls.size() - 1)].get_instance_id())

func _focus_after_rebuild(id: int) -> void:
	var target := instance_from_id(id) as Control
	if is_instance_valid(target) and target.is_inside_tree() and target.is_visible_in_tree():
		target.grab_focus()

func _combo_changes(before: Dictionary, after: Dictionary) -> String:
	var old := Draft.rune_progress(before)
	var next := Draft.rune_progress(after)
	var changes: PackedStringArray = []
	for family: String in Draft.COMBOS:
		var a := int(old.get(family, 0))
		var b := int(next.get(family, 0))
		var old_threshold := 4 if a >= 4 else (2 if a >= 2 else 0)
		var next_threshold := 4 if b >= 4 else (2 if b >= 2 else 0)
		if old_threshold != next_threshold:
			changes.append("%s bonus lost" % family if next_threshold == 0 else "%s %d/4 · %s" % [
				family, next_threshold, Draft.COMBOS[family][next_threshold][0]])
	return "\n".join(changes)

## A cleared boss entitles the player to one free relic.
func _add_rewards() -> void:
	var top := HBoxContainer.new()
	var note := ArenaUi.label("Choose a relic", 20, ArenaUi.INK)
	note.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(note)
	_clock = ArenaUi.label("", 20, ArenaUi.SUN)
	top.add_child(_clock)
	top.add_child(ArenaUi.button("Shared pool", _show_pool))
	_box.add_child(top)
	var cards := GridContainer.new()
	cards.columns = 3
	cards.add_theme_constant_override("h_separation", 8)
	cards.add_theme_constant_override("v_separation", 8)
	_box.add_child(cards)
	for i in rounds.shop.rewards.size():
		cards.add_child(_reward_card(i))
	cards.add_child(ArenaUi.button("Keep relic" if Draft.owned_of_kind(rounds.shop.build, "r") != "" else "Pass", _ready_up))

func _reward_card(i: int) -> Button:
	var id: String = rounds.shop.rewards[i].id
	var card := ArenaUi.button("", _take.bind(i))
	card.disabled = _done or not Draft.can_take(rounds.shop.build, id)
	card.custom_minimum_size = Vector2(236, 172)
	var text := _card_text(card)
	_line_on_card(text, "Equipped" if card.disabled else "Relic", id)
	_describe(card, text, id)
	return card

func _line_on_card(text: VBoxContainer, label: String, id: String) -> void:
	text.add_child(_line(label, 14, Draft.color(id)))
	text.add_child(_line(Draft.title(id), 20, ArenaUi.INK))

func _card(i: int) -> Button:
	var shop := rounds.shop
	var id: String = shop.offers[i]
	var card := ArenaUi.button("", _buy.bind(i))
	card.disabled = _done or not shop.can_buy(i)
	var text := _card_text(card)
	if id == "":
		var sold := ArenaUi.heading("EMPTY", 24)
		sold.size_flags_vertical = SIZE_EXPAND_FILL
		sold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sold.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.add_child(sold)
		return card
	var label := _kind_label(id)
	if not Draft.can_take(shop.build, id):
		label += " · Equipped limit"
	_line_on_card(text, label, id)
	_add_skill_preview(text, id)
	_describe(card, text, id)
	text.add_child(_line("%d gold" % Draft.cost(id), 18, ArenaUi.GOLD if shop.gold >= Draft.cost(id) else ArenaUi.DANGER))
	return card

func _add_skill_preview(text: VBoxContainer, id: String) -> void:
	if Draft.kind(id) in ["w", "s", "u"]:
		var level := Draft.level_for_round(rounds.round_no + 1)
		text.add_child(_line(Draft.skill_preview(id, level, rounds.shop.build), 14, Draft.color(id)))

func _kind_label(id: String) -> String:
	match Draft.kind(id):
		"w": return "LMB"
		"s": return "RMB"
		"u": return "F"
		"n": return "%s Rune · %s" % [PvpPickup.TIER_NAMES[Draft.rune_tier(id)], " + ".join(Draft.rune_families(id))]
		"p": return "Passive"
		_: return Draft.KIND_NAMES[Draft.kind(id)]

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
	var shop := rounds.shop
	var old := Draft.replaces(shop.build, id)
	if Draft.kind(id) == "n" and Draft.can_take(shop.build, id):
		if old != "":
			about += "\nChoose a rune to replace."
		else:
			var next := Draft.bought(shop.build, id)
			var changes := _combo_changes(shop.build, next)
			about += "\n" + (_combo_text(next) if changes.is_empty() else changes)
		old = ""
	if old != "":
		about = "Swaps out %s. %s" % [Draft.title(old), about]
	var body := _line(about, 14, ArenaUi.MUTED)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.clip_text = true
	body.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	text.add_child(body)
	_stock_cards[card] = [id, about]
	card.tooltip_text = about + "\n" + _stock_text(id)

func _line(content: String, px: int, color: Color) -> Label:
	var node := ArenaUi.label(content, px, color)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.mouse_filter = MOUSE_FILTER_IGNORE
	return node
