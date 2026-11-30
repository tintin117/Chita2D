class_name ExtractionLevel extends Node
## What the two halves of an Extraction day share. scenes/pvp_match.gd adds one of them: the camp by daylight
## (ExtractionDay) or the wilds by night (Extraction). Between them the run lives in Net.settings.camp (ExtractionRules).

var arena: Node                 ## the match
var map: WorldMap
var camp := {}
var hud: Control                ## set by the level; the match puts it on its UI layer

## Called by the match before it spawns anybody: make the map.
func build(_world: WorldMap) -> void:
	pass

## A bot that knows how to play this level.
func make_bot() -> BotBrain:
	return BotBrain.new()

## Called by the match for each player, in slot order, before add_child. Everyone is one team and nobody can hurt
## anybody: the enemy is out there.
func seat(p: Player, index: int) -> void:
	p.team = 1   # Blue: red name tags would read as enemies
	p.friendly_fire = false
	p.position = _spawn_at(index)

func _spawn_at(_place: int) -> Vector2:
	return Vector2.ZERO

func respawn_point(id: int) -> Vector2:
	return _spawn_at(arena._players[id].player_index)

## Host only, at match go.
func start() -> void:
	pass

func on_fragged(_victim: Player) -> void:
	pass

func on_left(_id: int) -> void:
	pass

func _enter_tree() -> void:
	Player.truce = true

func _exit_tree() -> void:
	Player.truce = false

## Gives a player everything the camp has earned them: gear, skill ranks, and the house / meal / hunger bonus.
## Same result on every peer.
func equip(p: Player) -> void:
	var record := ExtractionRules.member(camp, p.peer_id)
	for slot: String in Item.SLOTS:
		if record.gear[slot] > 0:
			p.equipment[slot] = ExtractionRules.gear_item(slot, record.gear[slot])
		else:
			p.equipment.erase(slot)
	var extra := Item.new()
	extra.mods = ExtractionRules.bonus_mods(camp, p.peer_id, p.hero.max_hp)
	p.equipment["camp"] = extra
	p.prog.ranks.assign(record.ranks)
	p.recalc_stats()
	if not p.down:
		p.hp = p.max_hp
		p.hp_changed.emit(p.hp, p.max_hp)

func equip_all() -> void:
	for p: Player in arena._players.values():
		equip(p)

## Keeps the camera on the map.
func limit_camera(area: Rect2) -> void:
	var cam := get_tree().get_first_node_in_group("camera") as GameCamera
	if cam:
		cam.limit_left = int(area.position.x)
		cam.limit_top = int(area.position.y)
		cam.limit_right = int(area.end.x)
		cam.limit_bottom = int(area.end.y)

## A soft round light, `radius` world px across its half.
static func light(color: Color, radius: float, energy := 1.0) -> PointLight2D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	var node := PointLight2D.new()
	node.texture = tex
	node.texture_scale = radius / 128.0
	node.color = color
	node.energy = energy
	return node
