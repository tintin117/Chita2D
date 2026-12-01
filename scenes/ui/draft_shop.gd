class_name DraftShop extends Control
## The Draft Rounds intermission shop, including reward picks and rune swaps.

const CARD := Vector2(206, 216)
const UPGRADE := {"w": "Increases damage and shortens attack cooldown."}

var rounds: DraftRounds
var _heading := ""
var _income := 0
var _done := false
var _box: VBoxContainer
var _clock: Label
var _lock_buttons: Array[Button] = []
var _reroll_button: Button
var _swap_offer := -1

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

func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(_clock):
		return
	var left: float = rounds.arena._time_left
	_clock.text = "Next round in %d" % ceili(left)
	if left <= 0.0 and not _done:
		_ready_up()

func _ready_up() -> void:
	_done = true
	rounds.submit()
	if visible:   # in a solo match the next round starts only after SHOP_MIN: the panel stays, greyed out
		_rebuild(0)

func _buy(i: int, swap := "") -> void:
	var shop := rounds.shop
	if _done or not shop.can_buy(i):
		return
	if swap == "" and Draft.kind(shop.offers[i]) == "n" and Draft.runes(shop.build).size() >= Draft.MAX_RUNES:
		_swap_offer = i
		_rebuild(0)
		return
	if shop.buy(i, swap):
		_swap_offer = -1
		Sfx.play("coin")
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
		rounds.bought()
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
	var map_notice := ArenaUi.label(rounds.next_arena_notice(), 17, ArenaUi.SUN)
	map_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(map_notice)
	if not _done and _swap_offer >= 0:
		_add_rune_swap(shop)
		_take_focus(0)
		return
	if not shop.rewards.is_empty():
		_add_rewards()
		_take_focus(focus)
		return

	var top := HBoxContainer.new()
	var gold := ArenaUi.heading("%d gold" % shop.gold, 28)
	top.add_child(gold)
	var text := "   +%d this round.  Save for interest: +%d next time." % [_income, Draft.interest(shop.gold)]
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
		button.tooltip_text = Draft.describe(id)
		row.add_child(button)
	_box.add_child(ArenaUi.button("Back", func() -> void:
		_swap_offer = -1
		_rebuild(offer)))

func _take_focus(focus: int) -> void:
	var controls := ArenaUi.focusable(_box)
	if not controls.is_empty():
		ArenaUi.defer_focus(controls[clampi(focus, 0, controls.size() - 1)])

## The big reward after a fight: three cards, take one.
func _add_rewards() -> void:
	var top := HBoxContainer.new()
	var boss_reward := Draft.is_boss(rounds.round_no)
	var note := ArenaUi.label("Choose a relic. Ranks grow on rounds 11–15." if boss_reward else "Pick your reward.", 20, ArenaUi.INK)
	note.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(note)
	_clock = ArenaUi.label("", 20, ArenaUi.SUN)
	top.add_child(_clock)
	_box.add_child(top)
	var cards := GridContainer.new()
	cards.columns = 3
	cards.add_theme_constant_override("h_separation", 8)
	cards.add_theme_constant_override("v_separation", 8)
	_box.add_child(cards)
	for i in rounds.shop.rewards.size():
		cards.add_child(_reward_card(i))

func _reward_card(i: int) -> Button:
	var reward: Dictionary = rounds.shop.rewards[i]
	var card := ArenaUi.button("", _take.bind(i))
	card.disabled = _done
	var text := _card_text(card)
	if Draft.is_boss(rounds.round_no):
		card.custom_minimum_size = Vector2(236, 172)
	var id: String = reward.id
	if id == "":
		if reward.gold == 0:
			text.add_child(_line("Keep your relic", 20, ArenaUi.INK))
			return card
		text.add_child(_line("Bounty", 14, ArenaUi.GOLD))
		text.add_child(_line("%d gold" % reward.gold, 28, ArenaUi.GOLD))
		return card
	var level := Draft.level_of(rounds.shop.build, id)
	var change := "Rank %d > %d" % [level, level + reward.levels] if level > 0 else "free, Rank %d" % reward.levels
	if Draft.kind(id) != "w":
		change = "free"
	if Draft.kind(id) == "r":
		change = "Rank %d/%d" % [Draft.relic_rank_for_round(rounds.round_no + 1), Draft.RELIC_GROWTH.size()]
	text.add_child(_line("%s   %s" % [_kind_label(id), change], 14, Draft.color(id)))
	text.add_child(_line(Draft.title(id), 20, ArenaUi.INK))
	_add_skill_preview(text, id)
	_describe(card, text, id, reward.levels)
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
	var change := ""
	if level > 0:
		change = "   Copy %d > %d" % [level, level + 1] if Draft.kind(id) == "n" else "   Rank %d > %d" % [level, level + 1]
	text.add_child(_line(_kind_label(id) + change, 14, Draft.color(id)))
	text.add_child(_line(Draft.title(id), 20, ArenaUi.INK))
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

func _describe(card: Button, text: VBoxContainer, id: String, ranks := 1) -> void:
	var about := Draft.describe(id)
	if Draft.level_of(rounds.shop.build, id) > 0:
		about = UPGRADE.get(Draft.kind(id), about)
	var shop := rounds.shop
	if id == Draft.BONK:
		about = Draft.bonk_rank_description(Draft.level_of(shop.build, id) + ranks)
	var old := Draft.replaces(shop.build, id)
	if Draft.kind(id) == "n":
		about += "\n" + ("Choose a rune to replace." if old != "" else _combo_text(Draft.bought(shop.build, id)))
		old = ""
	elif Draft.kind(id) == "r":
		var rank := Draft.relic_rank_for_round(rounds.round_no + 1)
		about += "\n" + Draft.relic_rank_text(id, rank)
		if rank < Draft.RELIC_GROWTH.size():
			about += "\n" + Draft.relic_rank_text(id, Draft.RELIC_GROWTH.size())
	elif Draft.kind(id) in ["w", "s", "u"]:
		about += "\nAutomatic growth through Lv %d. Double gains at Lv 4 and 8." % Draft.GROWTH_CAP
	if old != "":
		about = "Swaps out %s.  %s" % [Draft.title(old), about]
	var rank := Draft.relic_rank_for_round(rounds.round_no + 1)
	var summary := Draft.relic_card_text(id, rank) if Draft.kind(id) == "r" else about
	var body := _line(summary, 14, ArenaUi.MUTED)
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
