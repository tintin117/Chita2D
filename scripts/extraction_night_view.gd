class_name ExtractionNightView extends RefCounted
## How a night looks: darkness, a pool of light round every player and the gate, and something to see on every node
## (a tree, a rock, a patch of plants) that goes when it is picked clean. Visuals only. Nodes go under the map so they
## y-sort.

const NIGHT := Color(0.34, 0.4, 0.66)
const PLAYER_LIGHT := 0.4      ## each; a group standing together adds up
const TERRAIN := "res://assets/tiny_swords/terrain/"
const PLANTS := {"veg": 41, "herb": 44, "seed": 20, "essence": 68}   ## isometric tile per kind

var raid: Extraction
var sprites: Array[Sprite2D] = []   ## one per node

func build() -> void:
	var dark := CanvasModulate.new()
	dark.color = NIGHT
	raid.map.add_child(dark)
	for p: Player in raid.arena._players.values():
		p.add_child(ExtractionLevel.light(Color(1.0, 0.86, 0.62), 420.0, PLAYER_LIGHT))
	var beacon := ExtractionLevel.light(Color(0.35, 1.0, 0.6), 460.0, 0.35)
	beacon.position = raid.gate
	raid.map.add_child(beacon)
	for node: Dictionary in raid.nodes:
		var s := _art(node.kind)
		s.position = node.pos
		raid.map.add_child(s)
		sprites.append(s)
		s.add_child(ExtractionLevel.light(ExtractionRules.COLORS[node.kind], 150.0 / s.scale.x,
			0.55 if node.kind == "essence" else 0.28))

## The picture for a node: its foot on the node.
static func _art(kind: String) -> Sprite2D:
	match kind:
		"wood":
			var tree := Sprite2D.new()
			tree.texture = load(TERRAIN + "Tree1.png")
			tree.hframes = 8
			tree.offset = Vector2(0, -92)
			tree.scale = Vector2.ONE * 0.95
			return tree
		"stone", "iron":
			var rock := Sprite2D.new()
			rock.texture = load(TERRAIN + ("Rocks/Rock2.png" if kind == "stone" else "Rocks/Rock3.png"))
			rock.offset = Vector2(0, -14)
			rock.scale = Vector2.ONE * 1.7
			if kind == "iron":
				rock.self_modulate = Color(1.5, 0.85, 0.55)
			return rock
	var plant := WorldMap._iso_sprite(PLANTS[kind], 3.0)
	if kind == "essence":
		plant.self_modulate = Color(0.55, 1.5, 1.8)
	return plant

## A node lost a unit: picked clean, it disappears (a tree leaves its stump).
func refresh_node(index: int) -> void:
	if raid.nodes[index].left > 0:
		return
	var s := sprites[index]
	if raid.nodes[index].kind == "wood":
		s.texture = load(TERRAIN + "Stump 1.png")
		s.hframes = 1
		for child in s.get_children():
			child.queue_free()
	else:
		s.visible = false
