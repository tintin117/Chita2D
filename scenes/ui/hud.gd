class_name Hud extends CanvasLayer
## Creates one HeroPanel per player (HP, gear, dash pips, the kit: LMB / RMB / passive / ult) and the boss bar.

const HINTS := [["LMB", "RMB", "F"], ["RT", "B", "Y"]]

var with_sheet := true   ## the Tab character sheet pauses the tree, so online matches turn it off
var online := false      ## one local player: always the P1 hints
var _panels: Array[HeroPanel] = []

## One player's bar sits at the bottom centre; with two on one screen they sit left and right of it.
func add_player(p: Player) -> void:
	var panel := HeroPanel.new()
	panel.player = p
	_panels.append(panel)
	if _panels.size() == 2:
		_panels[0].side = -1
		panel.side = 1
	add_child(panel)

var _boss_bar := BossBar.new()

func _ready() -> void:
	layer = 8   # over the Fog mist (FogOverlay, layer 5): the hero panel never sinks into it
	_boss_bar.size = Vector2(580, 55)
	add_child(_boss_bar)
	if with_sheet:
		add_child(CharacterSheet.new())

func _process(_delta: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	_boss_bar.position = Vector2((vp.x - _boss_bar.size.x) / 2.0, 24)

class BossBar extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var boss := get_tree().get_first_node_in_group("boss") as Enemy
		if boss == null:
			return
		ArenaUi.plate(self, Rect2(Vector2.ZERO, size))
		var track := Rect2(20, 35, size.x - 40, 8)
		var ratio := clampf(float(boss.hp) / boss.max_hp, 0, 1)
		draw_rect(track, ArenaUi.NIGHT)
		draw_rect(Rect2(track.position, Vector2(track.size.x * ratio, track.size.y)), Color("#d8775e"))
		draw_string(ArenaUi.DISPLAY, Vector2(0, 28), "BLACK LANCER", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, ArenaUi.SUN)
