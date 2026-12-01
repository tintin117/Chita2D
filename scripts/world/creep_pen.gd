@tool  # ponytail: only so the in-editor test runner can instantiate it, like WorldMap
class_name CreepPen extends WorldMap
## One player's private yard for the Draft Rounds creep rounds: the training room, walled, placed far off the arena, so
## nothing in one yard (a body, a shot, a blast, a dash) reaches another. The same yard on every map. Unlike the base
## map it sits away from the origin, so its water queries take world positions.

const FIRST := Vector2(0, 20000)   ## the first yard's node position: well below every arena
const GAP := 6000.0                ## between yards: past any skill's reach, the view and the sounds

## Call once, after add_child (to a parent at the origin).
func build_yard(seat: int, build_visuals := true) -> void:
	generate_gym(build_visuals)   # built at the origin, then moved
	position = FIRST + Vector2(seat * GAP, 0)
	spawn_point += position   # the yard's centre, in world px

func is_water(pos: Vector2) -> bool:
	return super(pos - position)
