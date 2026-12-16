## hun0fx effect root. Starts and stops each GPUParticles3D layer on the Unity timeline
## (start delay, emission duration, bursts), then frees itself when a one-shot is done.
@tool
class_name HunFXEffect
extends Node3D

## Catalog id, e.g. "Hit_01_Fire".
@export var effect_id := ""
## Length in seconds; -1 = loops until stop().
@export var duration := -1.0
@export var autoplay := true
## Editor only: tick to play the effect in the 3D viewport (it repeats). Does nothing in a running game.
@export var preview := false:
	set(v):
		preview = v
		if Engine.is_editor_hint() and is_inside_tree():
			if v: play()
			else: _stop_preview()
## Free the node when a one-shot effect has finished.
@export var auto_free := true
@export_range(0.25, 3.0) var tempo := 1.0:
	set(v): tempo = v; _apply_tempo()
@export_range(0.0, 3.0) var intensity := 1.0:
	set(v): intensity = v; _apply_instance("hunfx_intensity", v)
## Hue rotation in degrees (recolor). 0 = original colors.
@export_range(-180.0, 180.0) var hue_shift := 0.0:
	set(v): hue_shift = v; _apply_instance("hunfx_hue", v)
@export_range(0.0, 2.0) var saturation := 1.0:
	set(v): saturation = v; _apply_instance("hunfx_saturation", v)
## One entry per layer: {node: NodePath, start: float, stop: float (-1 = until the effect stops), life: float}
@export var timeline: Array[Dictionary] = []

## Return to the pool instead of being freed when a one-shot finishes (set by spawn(); off for effects placed in the editor).
var pooled := false

signal finished

## Folder that holds the converted effect scenes (<id>.tscn). Found automatically: addons/hun0fx/fx, or a hun0fx/fx folder at the project root (0.5 layout).
static var fx_dir := ""
## Finished instances kept per effect id for reuse by spawn(). 0 = no pooling.
static var pool_size := 8
static var _scenes := {}
static var _pool := {}
static var _queue: Array[String] = []   ## waiting to be made ready, see preload_effects
static var _warming := false
static var _hurry := false
const WARM_MS := 4   ## time per frame spent on it (one material can take longer)
const HURRY_MS := 50 ## the same while a loading screen hides the game (see catch_up)

static func _dir() -> String:
	if fx_dir == "":
		fx_dir = "res://addons/hun0fx/fx/" if DirAccess.dir_exists_absolute("res://addons/hun0fx/fx") else "res://" + "hun0fx/fx/"   # (split so move_into_addons.py leaves it alone)
	return fx_dir

## res://.../catalog.json next to the effect scenes.
static func catalog_path() -> String:
	return _dir().path_join("../catalog.json").simplify_path()

## The PackedScene of an effect (loaded once, then cached).
static func get_scene(id: String) -> PackedScene:
	if not _scenes.has(id):
		var sc := load(_dir() + id + ".tscn") as PackedScene
		if sc == null:
			push_error("hun0fx: no effect '%s' in %s" % [id, _dir()])
			return null
		_scenes[id] = sc
	return _scenes[id]

## Chita: get these effects ready while the game runs, so the first cast does not freeze it. Returns at once.
## Loading the scene is the small part; what hurts is the first use of each material, which compiles its shader (an effect
## has dozens: up to 0.6 s in one go on a cold shader cache). So the files load on Godot's loader threads and the
## materials are compiled here one by one, WARM_MS per frame. A cast that comes first just does the rest itself.
## Do not move the compiling to a worker thread: it was tried, and Godot's particle shader compiler crashes or deadlocks
## there as soon as the main thread casts, swaps hero or quits.
## The newest request goes to the front of the queue: the main menu queues every hero's effects, and the hero you then
## pick jumps ahead of them. Cold, one particle shader with turbulence takes ~220 ms and cannot be split, so the
## earlier this runs (the menu, not the fight) the better.
static func preload_effects(ids: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return   # nothing to draw
	var fresh: Array[String] = []
	for id: String in ids:
		if not _scenes.has(id) and not fresh.has(id):
			_queue.erase(id)
			fresh.append(id)
	for i in range(fresh.size() - 1, -1, -1):
		_queue.push_front(fresh[i])
	if not _warming:
		_warm()

static func _warm() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	_warming = true
	await tree.process_frame   # not in the middle of building the hero
	var t := Time.get_ticks_msec()
	while not _queue.is_empty():
		var id: String = _queue.pop_front()
		var path := _dir() + id + ".tscn"
		ResourceLoader.load_threaded_request(path)
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
			t = Time.get_ticks_msec()
		var sc := ResourceLoader.load_threaded_get(path) as PackedScene
		if sc == null:
			continue   # get_scene reports it if it is ever played
		_scenes[id] = sc
		var state := sc.get_state()
		for n in state.get_node_count():
			for p in state.get_node_property_count(n):
				var m: Variant = state.get_node_property_value(n, p)
				if not m is Material:
					continue
				m.get_rid()   # compiles
				if Time.get_ticks_msec() - t >= (HURRY_MS if _hurry else WARM_MS):
					await tree.process_frame
					t = Time.get_ticks_msec()
	_warming = false
	_hurry = false

## Effects still waiting to be made ready (queued and not yet started).
static func pending() -> int:
	return _queue.size()

## True once every queued effect is ready.
static func idle() -> bool:
	return not _warming and _queue.is_empty()

## Chita: call this every frame from a screen that hides the game (the boot screen, a loading screen, a wipe holding
## the screen covered). While effects are left to make ready it spends most of each frame on them instead of WARM_MS.
## Returns true once nothing is left.
static func catch_up() -> bool:
	if idle():
		return true
	_hurry = true
	return false

## Instance an effect by catalog id, add it under `parent` and place it (global transform). Plays immediately.
## Reuses a finished instance of the same effect when one is pooled; tuning (tempo, intensity, hue, saturation,
## hidden layers) starts from the defaults every time. Forward is -Z (Unity +Z). For effects whose catalog entry
## has orientation.forward "+X", turn the transform -90° around Y.
static func spawn(id: String, parent: Node, at: Transform3D = Transform3D.IDENTITY) -> HunFXEffect:
	var fx: HunFXEffect = null
	var list: Array = _pool.get(id, [])
	while list.size() > 0 and fx == null:
		var c = list.pop_back()
		if is_instance_valid(c): fx = c
	if fx == null:
		var sc := get_scene(id)
		if sc == null: return null
		fx = sc.instantiate() as HunFXEffect
		fx.pooled = pool_size > 0
		parent.add_child(fx)
	else:
		fx._reset_tuning()
		parent.add_child(fx)
		fx.play()
	fx.global_transform = at
	return fx

## Compile the shaders of these effects before they are first seen (avoids a hitch on the first hit):
## plays each one for a few frames in front of `camera`, then pools it. Await it on a loading screen:
##     await HunFXEffect.warmup(["Hit_01_Fire", "Slash_fire"], self, $Camera3D)
static func warmup(ids: Array, parent: Node, camera: Camera3D = null, frames := 3) -> void:
	var at := Transform3D.IDENTITY
	if camera:
		at = Transform3D(Basis(), camera.global_transform * Vector3(0, 0, -4))
	var made: Array[HunFXEffect] = []
	for id in ids:
		var fx := spawn(id, parent, at)
		if fx == null: continue
		fx.pooled = pool_size > 0
		for c in fx.find_children("*", "GPUParticles3D", true, false):
			(c as GPUParticles3D).emitting = true      # every layer at once, so every material is drawn
		made.append(fx)
	for i in frames:
		await parent.get_tree().process_frame
	for fx in made:
		if is_instance_valid(fx): fx._release()

## Free every pooled instance (e.g. when leaving a level).
static func clear_pool() -> void:
	for id in _pool:
		for fx in _pool[id]:
			if is_instance_valid(fx): fx.queue_free()
	_pool.clear()

var _t := 0.0
var _playing := false
var _stopping := false
var _state: Array = []
var _end := 0.0

func _ready() -> void:
	for e in timeline:
		var p := get_node_or_null(e.node) as GPUParticles3D
		if p: p.emitting = false
	if Engine.is_editor_hint():
		if preview: play()
	elif autoplay:
		play()

## Restart from the beginning.
func play() -> void:
	_t = 0.0
	_playing = true
	_stopping = false
	_state.clear()
	_end = 0.0
	for e in timeline:
		var p := get_node_or_null(e.node) as GPUParticles3D
		if p:
			p.emitting = false
			p.restart()
			p.emitting = false
		_state.append(0)
		var stop_t: float = e.stop if e.stop >= 0.0 else e.start
		_end = max(_end, stop_t + e.life)
	_apply_tempo()
	_apply_instance("hunfx_intensity", intensity)
	_apply_instance("hunfx_hue", hue_shift)
	_apply_instance("hunfx_saturation", saturation)
	set_process(true)

## Chita, for an invisible warm-up copy only: every layer shown and emitting now, ignoring the timeline. Godot skips a
## particle layer that is not emitting, so a layer that starts late (or is hidden until a spell shows it) would
## otherwise compile its shaders on its first real draw, in the middle of a fight.
func emit_all_layers() -> void:
	for p: GPUParticles3D in find_children("*", "GPUParticles3D", true, false):
		p.visible = true
		p.restart()
		p.emitting = true
	for i in _state.size():
		_state[i] = 1

## Stop emitting; live particles finish. clear = true removes them at once (a projectile on contact).
func stop(clear := false) -> void:
	for e in timeline:
		var p := get_node_or_null(e.node) as GPUParticles3D
		if p:
			if clear: p.restart()   # drops the live particles
			p.emitting = false
	for i in _state.size(): _state[i] = 2
	_end = _t if clear else _t + _max_life()
	_stopping = true        # loops too: finished fires (and the node is freed / pooled) once the last particle is gone

func is_playing() -> bool:
	return _playing

## Show or hide layers. `layer` is a layer name (catalog emitters[].name, e.g. "Sparks_A"),
## a role (catalog emitters[].role, e.g. "sparks" — hides every layer with that role) or a node name.
func set_layer_visible(layer: String, visible_: bool) -> void:
	for e in timeline:
		var n := str(e.node)
		if n == layer or e.get("layer", "") == layer or e.get("role", "") == layer:
			var p := get_node_or_null(e.node) as GPUParticles3D
			if p: p.visible = visible_

## Layer names with their roles, in timeline order (one entry per catalog emitter).
func get_layers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	for e in timeline:
		var l: String = e.get("layer", str(e.node))
		if seen.has(l): continue
		seen[l] = true
		out.append({"layer": l, "role": e.get("role", ""), "start": e.start})
	return out

func _max_life() -> float:
	var m := 0.0
	for e in timeline: m = max(m, e.life)
	return m

func _process(delta: float) -> void:
	var editor := Engine.is_editor_hint()
	if not _playing or (editor and not preview):
		return
	_t += delta * tempo
	for i in timeline.size():
		var e: Dictionary = timeline[i]
		var p := get_node_or_null(e.node) as GPUParticles3D
		if p == null: continue
		if _state[i] == 0 and _t >= e.start:
			p.restart()
			p.emitting = true
			_state[i] = 1
		elif _state[i] == 1 and e.stop >= 0.0 and _t >= e.stop and not p.one_shot:
			p.emitting = false
			_state[i] = 2
	var done: bool = (duration >= 0.0 and _t >= max(_end, duration)) or (_stopping and _t >= _end)
	if done:
		if editor:                      # editor preview: short pause, then replay
			if _t >= max(_end, duration) + 0.6: play()
			return
		_playing = false
		finished.emit()
		if auto_free:
			if pooled: _release()
			else: queue_free()

## Back into the pool (or freed when the pool for this id is full).
func _release() -> void:
	_playing = false
	set_process(false)
	for c in finished.get_connections():      # connections belonged to the previous use
		finished.disconnect(c.callable)
	var list: Array = _pool.get(effect_id, [])
	if not pooled or pool_size <= 0 or list.size() >= pool_size or effect_id == "":
		queue_free()
		return
	for e in timeline:
		var p := get_node_or_null(e.node) as GPUParticles3D
		if p: p.emitting = false
	if get_parent(): get_parent().remove_child(self)
	list.append(self)
	_pool[effect_id] = list

func _reset_tuning() -> void:
	tempo = 1.0; intensity = 1.0; hue_shift = 0.0; saturation = 1.0
	for e in timeline:
		var p := get_node_or_null(e.node) as GPUParticles3D
		if p: p.visible = true

func _stop_preview() -> void:
	_playing = false
	for e in timeline:
		var p := get_node_or_null(e.node) as GPUParticles3D
		if p:
			p.emitting = false
			p.restart()
			p.emitting = false

func _apply_tempo() -> void:
	for c in find_children("*", "GPUParticles3D", true, false):
		(c as GPUParticles3D).speed_scale = tempo

var _unique := false
func _apply_instance(name_: StringName, v: float) -> void:
	if not is_inside_tree(): return
	var neutral := intensity == 1.0 and hue_shift == 0.0 and saturation == 1.0
	if neutral and not _unique: return          # keep the shared materials untouched
	for c in find_children("*", "GPUParticles3D", true, false):
		var gi := c as GeometryInstance3D
		var m := gi.material_override as ShaderMaterial
		if m == null: continue
		if not _unique: m = m.duplicate(); gi.material_override = m
		m.set_shader_parameter(name_, v)
	_unique = true
