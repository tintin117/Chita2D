class_name ExtractionPanel extends Control
## A building's menu at the day camp: build / upgrade it, and its work (kitchen: cook and eat; forge: craft gear;
## shrine: train skills). Anyone may do the work for anyone, so a player can feed and equip a bot. Every button asks the
## host (ExtractionDay.request); the panel redraws when the new camp arrives. Esc / B closes it.
## Also here: Dawn, the report that ends a night.

const WIDTH := 900.0
const SLOT_NAMES := {"weapon": "Weapon", "armor": "Armor", "trinket": "Trinket"}

var day: ExtractionDay
var station := ""
var who := 0                  ## the player the work is for
var _box: VBoxContainer
var _focus: Array[Button] = []
var stale := false            ## the camp changed: redraw once next frame, however many changes arrived

func _ready() -> void:
	theme = ArenaUi.THEME
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	ArenaUi.scrim(self, 0.55)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var frame := ArenaUi.OrnatePanel.new(false)
	frame.custom_minimum_size.x = WIDTH
	center.add_child(frame)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 5)
	frame.add_child(_box)
	if who == 0:
		who = Net.local_id()
	refresh()

func _process(_delta: float) -> void:
	if stale:
		stale = false
		refresh()

func _unhandled_input(event: InputEvent) -> void:
	if ArenaUi.back_pressed(event) and not ChatBox.typing:
		get_viewport().set_input_as_handled()
		day.close()

## "+15% damage, +20 health" for a set of gear / meal mods.
static func effects(mods: Dictionary) -> String:
	var parts: PackedStringArray = []
	if mods.get("max_hp", 0) != 0:
		parts.append("%+d health" % mods.max_hp)
	for stat: String in ["damage", "speed"]:
		if mods.get(stat, 0.0) != 0.0:
			parts.append("+%d%% %s" % [roundi(mods[stat] * 100.0), stat])
	if mods.get("cooldown", 0.0) != 0.0:
		parts.append("%d%% shorter cooldowns" % roundi(mods.cooldown * 100.0))
	return ", ".join(parts) if not parts.is_empty() else "No bonus, but it fills you up"

func refresh() -> void:
	var previous := -1
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focused is Button:
		previous = _focus.find(focused)
	_focus.clear()
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var camp := day.camp
	var info: Dictionary = ExtractionRules.BUILDINGS[station]
	var level := ExtractionRules.level(camp, station)

	var head := HBoxContainer.new()
	var title := ArenaUi.heading("%s%s" % [info.name, "  (level %d)" % level if level > 0 else "  (not built)"], 32)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_button("Close (Esc)", day.close))
	_box.add_child(head)
	_line(info.text, ArenaUi.MUTED, 16)
	_line("In stock: %s" % ExtractionRules.amounts(camp.stock), ArenaUi.GOLD, 18)

	if level < ExtractionRules.MAX_LEVEL:
		var price := ExtractionRules.build_cost(camp, station)
		_row("%s to level %d" % ["Upgrade" if level > 0 else "Build", level + 1], ExtractionRules.amounts(price),
			[["Build" if level == 0 else "Upgrade", ["build", station]]])
	else:
		_line("Fully built.", ArenaUi.MOSS, 16)
	_box.add_child(HSeparator.new())

	match station:
		"kitchen":
			_kitchen(level)
		"forge":
			_forge()
		"shrine":
			_shrine()
		"farm":
			_line("The field has %d plots. Water a crop every day or it does not grow." % camp.plots.size())
			for id: String in ExtractionRules.CROPS:
				var c: Dictionary = ExtractionRules.CROPS[id]
				_line("%s: ripe after %d watered %s, gives %d %s and the seed back" % [c.name, c.nights,
					"day" if c.nights == 1 else "days", c.amount, ExtractionRules.NAMES[c.kind].to_lower()], ArenaUi.INK, 16)
			_line("Near a plot, Q changes what you plant.", ArenaUi.MUTED, 16)
		"store":
			_line("Night packs hold %d." % ExtractionRules.capacity(camp))
		"house":
			_line("The house gives everyone +%d health now." % (ExtractionRules.HOUSE_HP * level))
		"ward":
			_line("The threat bar fills %d%% slower at night." % roundi(ExtractionRules.WARD_SLOW * level * 100.0))
		"tower":
			_line("The way home charges %d%% faster at night." % roundi(ExtractionRules.TOWER_SPEED * level * 100.0))
	if not _focus.is_empty():
		var pick: Button = _focus[clampi(previous, 0, _focus.size() - 1)]
		if pick.disabled or previous < 0:   # fresh menu: start on something to do, not on Close (the first button)
			pick = _focus[0]
			for b: Button in _focus.slice(1):
				if not b.disabled:
					pick = b
					break
		ArenaUi.defer_focus(pick)

func _player() -> Player:
	return day.arena._players.get(who, day.me())

## "For: name", with a button to pick somebody else.
func _who_row(note: String) -> void:
	var p := _player()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := ArenaUi.label("For %s the %s%s" % [p.display_name, p.hero.display_name, note], 18, ArenaUi.SUN)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(label)
	if day.arena._players.size() > 1:
		row.add_child(_button("Someone else >", func() -> void:
			var ids: Array = day.arena._players.keys()
			ids.sort()
			who = ids[(ids.find(who) + 1) % ids.size()]
			refresh()))
	_box.add_child(row)

func _kitchen(level: int) -> void:
	var camp := day.camp
	var everyone: Array = day.arena._players.keys()
	var fed := everyone.size() - ExtractionRules.unfed(camp, everyone).size()
	var meal: String = ExtractionRules.member(camp, _player().peer_id).meal
	_who_row("   (ate: %s)" % ExtractionRules.RECIPES[meal].name if meal != "" else "   (has not eaten)")
	_line("Fed today: %d of %d.   Meals in the pantry: %d.   A meal lasts for the night." % [fed, everyone.size(),
		ExtractionRules.total(camp.pantry)], ArenaUi.MUTED, 16)
	for id: String in ExtractionRules.RECIPES:
		var r: Dictionary = ExtractionRules.RECIPES[id]
		var locked: bool = level < r.kitchen
		_row("%s  x%d" % [r.name, camp.pantry.get(id, 0)],
			"Needs Kitchen %d" % r.kitchen if locked else "%s   |   %s" % [effects(r.mods), ExtractionRules.amounts(r.cost)],
			[["Cook", ["cook", id]], ["Eat", ["eat", _player().peer_id, id]]])

func _forge() -> void:
	_who_row("")
	var record := ExtractionRules.member(day.camp, _player().peer_id)
	for slot: String in Item.SLOTS:
		var tier: int = record.gear[slot]
		var now := ExtractionRules.gear_item(slot, tier).display_name if tier > 0 else "nothing"
		if tier >= ExtractionRules.MAX_LEVEL:
			_row("%s: %s" % [SLOT_NAMES[slot], now], effects(ExtractionRules.gear_item(slot, tier).mods), [])
			continue
		var next := ExtractionRules.gear_item(slot, tier + 1)
		_row("%s: %s" % [SLOT_NAMES[slot], now], "%s (%s)   |   %s" % [next.display_name, effects(next.mods),
			ExtractionRules.amounts(ExtractionRules.gear_cost(slot, tier + 1))], [["Craft", ["forge", _player().peer_id, slot]]])

func _shrine() -> void:
	_who_row("")
	var p := _player()
	var names: Array[String] = [p.hero.basic_name, Hero.make_skill(p.hero.rmb_skill).display_name]
	if p.hero.ult_skill != "":
		names.append("%s focus" % Hero.make_skill(p.hero.ult_skill).display_name)
	for skill in names.size():
		var now := ExtractionRules.skill_level(day.camp, p.peer_id, skill)
		var top := ExtractionRules.MAX_LEVEL + (0 if skill == ExtractionRules.SKILL_FOCUS else 1)
		var text := "Mastered"
		if now < top:
			var gain := "start the night with %d%% of the ultimate ready" % roundi(minf(ExtractionRules.FOCUS_CHARGE * (now + 1), 1.0) * 100.0) \
				if skill == ExtractionRules.SKILL_FOCUS else "+%d%% damage, shorter cooldown" % roundi(Progression.SKILL_DAMAGE_PER_RANK * 100.0)
			text = "%s   |   %s" % [gain, ExtractionRules.amounts(ExtractionRules.train_cost(day.camp, p.peer_id, skill))]
		_row("%s  %s %d" % [names[skill], "level" if skill == ExtractionRules.SKILL_FOCUS else "rank", now], text,
			[["Train", ["train", p.peer_id, skill]]] if now < top else [])

func _line(text: String, color := ArenaUi.INK, px := 18) -> void:
	var label := ArenaUi.label(text, px, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(label)

## A title, a line of detail, and buttons [[caption, action]]. A button the rules refuse is greyed, and says why.
func _row(title: String, detail: String, buttons: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -4)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.add_child(ArenaUi.label(title, 18, ArenaUi.SUN))
	var reasons: PackedStringArray = []
	var made: Array[Button] = []
	for entry: Array in buttons:
		var why := ExtractionRules.refusal(day.camp, entry[1])
		var b := _button(entry[0], day.request.bind(entry[1]))
		b.disabled = why != ""
		b.tooltip_text = why
		made.append(b)
		if why != "" and why != "None cooked" and why not in reasons and not why in detail:
			reasons.append(why)
	var note := ArenaUi.label(detail + ("   (%s)" % reasons[0] if not reasons.is_empty() else ""), 15, ArenaUi.INK)
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	note.clip_text = true
	words.add_child(note)
	row.add_child(words)
	for b in made:
		row.add_child(b)
	_box.add_child(row)

func _button(caption: String, action: Callable) -> Button:
	var b := ArenaUi.button(caption, action)
	b.custom_minimum_size = Vector2(96, 36)
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	_focus.append(b)
	return b

## The report that ends a night, over the finished level: what came home, how the field did, who went hungry, and
## whether the camp is still standing.
class Dawn extends Control:
	var level: ExtractionLevel

	func _ready() -> void:
		theme = ArenaUi.THEME
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		ArenaUi.scrim(self, 0.86)
		var center := CenterContainer.new()
		center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(center)
		var frame := ArenaUi.OrnatePanel.new()
		frame.custom_minimum_size.x = 760
		center.add_child(frame)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		frame.add_child(box)
		var camp := level.camp
		var report: Dictionary = camp.report
		var line := func(text: String, color := ArenaUi.INK, px := 18) -> void:
			var label := ArenaUi.label(text, px, color)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(label)
		box.add_child(ArenaUi.heading("The camp has broken up" if camp.over else "Dawn of day %d" % camp.day, 40))
		line.call("Brought home: %s" % ExtractionRules.amounts(report.haul), ArenaUi.GOLD, 22)
		line.call("In stock: %s" % ExtractionRules.amounts(camp.stock))
		var field := "The field: %d grew overnight, %d ready to harvest" % [report.grew, report.ripe]
		if report.dry > 0:
			field += ", %d went unwatered" % report.dry
		line.call(field)
		var hungry: PackedStringArray = []
		for id: int in report.hungry:
			hungry.append(level.arena._name_of(id))
		if camp.over:
			line.call("Two nights running somebody had nothing to eat.", ArenaUi.SUN)
			line.call("You lasted %d %s." % [report.day, "day" if report.day == 1 else "days"], ArenaUi.SUN, 26)
		elif not hungry.is_empty():
			line.call("%s went hungry. One more hungry night ends the camp: farm and cook today." % ", ".join(hungry), ArenaUi.SUN)
		else:
			line.call("Everyone was fed.", ArenaUi.MOSS)
		box.add_child(HSeparator.new())
		var actions := HBoxContainer.new()
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(actions)
		var leave := ArenaUi.button("Leave", Net.leave)
		actions.add_child(leave)
		if multiplayer.is_server():
			var go := ArenaUi.button("Start a new camp" if camp.over else "Back to camp", _go_on, true)
			actions.add_child(go)
			ArenaUi.defer_focus(go)
		else:
			actions.add_child(ArenaUi.label("Waiting for the host", 16, ArenaUi.MUTED))
			ArenaUi.defer_focus(leave)

	func _go_on() -> void:
		if level.camp.over:
			Net.settings.erase("camp")
		Net.next_level()
