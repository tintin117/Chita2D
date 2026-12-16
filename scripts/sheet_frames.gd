class_name SheetFrames
## Builds SpriteFrames from horizontal strip sheets. Frame width = sheet width / count.
## Usage: SheetFrames.build({"idle": [path, 6], "run": [path, 4, 10.0, true]})
## Each entry: [texture_path, frame_count, fps = 10, loop = true, first_frame = 0]
## Multi-row sheets (the isometric packs: one row per facing): pass rows and the row to cut.

const FX := "res://assets/isometric_projecttile/"   ## frame-folder effects for play_once / seq

const FACE_HYSTERESIS := 0.17   ## rad (~10 deg) past a 45 deg facing boundary before the row flips: no flicker on the edge

static var _cache: Dictionary = {}

static func build(anims: Dictionary, row := 0, rows := 1) -> SpriteFrames:
	var key := "%s|%d/%d" % [anims, row, rows]
	if _cache.has(key):
		return _cache[key]
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	for anim_name: String in anims:
		var spec: Array = anims[anim_name]
		var tex: Texture2D = load(spec[0])
		var count: int = spec[1]
		var fw := tex.get_width() / float(count)
		var fh := tex.get_height() / float(rows)
		assert(tex.get_width() % count == 0, "%s: width %d not divisible by %d" % [spec[0], tex.get_width(), count])
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, spec[2] if spec.size() > 2 else 10.0)
		frames.set_animation_loop(anim_name, spec[3] if spec.size() > 3 else true)
		var first: int = spec[4] if spec.size() > 4 else 0
		for i in range(first, count):
			var atlas := AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = Rect2(i * fw, row * fh, fw, fh)
			frames.add_frame(anim_name, atlas)
	_cache[key] = frames
	return frames

## Units painted in this repo have their rows in facing order (SE first); the bought packs start one step earlier, at E.
const SE_FIRST := ["/10ChaosLord/", "/11Rogue/"]

## One SpriteFrames per facing of an 8-direction isometric sheet, always returned as SE, S, SW, W, NW, N, NE, E.
static func build_dirs(anims: Dictionary) -> Array[SpriteFrames]:
	var path: String = anims["idle"][0]
	var first := 0 if SE_FIRST.any(func(unit: String) -> bool: return unit in path) else 1   # the sheet row facing SE
	var out: Array[SpriteFrames] = []
	for r in 8:
		out.append(build(anims, (first + r) % 8, 8))
	return out

## Turns `s` to face `dir` by swapping in that facing's frames, keeping the animation, frame and play state.
static func face(s: AnimatedSprite2D, dirs: Array[SpriteFrames], dir: Vector2, snap := false) -> void:
	if dir == Vector2.ZERO or dirs.is_empty():
		return
	var cur := dirs.find(s.sprite_frames)   # row r faces (r + 1) * 45 deg: angle 0 (east) is row 7, +45 deg (south-east) row 0
	if not snap and cur >= 0 and absf(angle_difference((cur + 1) * PI / 4.0, dir.angle())) < PI / 8.0 + FACE_HYSTERESIS:
		return
	var f := dirs[facing_index(dir)]
	if s.sprite_frames == f:
		return
	var anim := s.animation
	var fr := s.frame
	var prog := s.frame_progress
	var playing := s.is_playing()
	s.sprite_frames = f   # this stops the sprite, so restore where it was
	s.animation = anim
	if playing:
		s.play(anim)
	s.set_frame_and_progress(fr, prog)

static func facing_index(dir: Vector2) -> int:
	return posmod(roundi(dir.angle() / (PI / 4.0)) - 1, 8)

## Fire-and-forget effect: plays a sheet once at pos, then frees itself.
static func play_once(parent: Node, pos: Vector2, path: String, count: int, fps := 20.0, sc := 1.0) -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	s.sprite_frames = seq(path, fps, false) if path.ends_with("/") else build({"fx": [path, count, fps, false]})
	s.position = pos
	s.scale = Vector2.ONE * sc
	parent.add_child(s)
	s.play("fx")
	s.animation_finished.connect(s.queue_free)
	return s

static var _art: Array[Texture2D] = []        ## every image under FX once loaded: kept for the whole run
static var _art_queue: Array[String] = []     ## still loading on a background thread
static var _art_total := 0

## Starts loading every image under FX (effect frames, arrows, spell sheets) on background threads, to keep them in
## memory for the whole run (~186 MB decoded). Otherwise the first play_once / seq of an effect reads up to 32 PNGs
## from disk mid-fight: a 50-330 ms freeze on a hero's first hit or skill. The boot screen calls this and waits for
## fx_loaded(); calling it again does nothing.
static func preload_fx() -> void:
	if _art_total > 0 or DisplayServer.get_name() == "headless":
		return
	_art_queue = _images(FX)
	_art_total = _art_queue.size()
	for p in _art_queue:
		ResourceLoader.load_threaded_request(p, "Texture2D")

## Takes what the background threads finished; true once every image is in memory (or preload_fx never ran).
static func fx_loaded() -> bool:
	for i in range(_art_queue.size() - 1, -1, -1):   # any order: the threads finish them in any order
		var p := _art_queue[i]
		var status := ResourceLoader.load_threaded_get_status(p)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var tex := ResourceLoader.load_threaded_get(p) as Texture2D
			if tex != null:
				_art.append(tex)
		_art_queue.remove_at(i)   # a failed one just loads the old way on first use
	return _art_queue.is_empty()

## 0..1 of preload_fx's images in memory.
static func fx_progress() -> float:
	return 1.0 if _art_total == 0 else 1.0 - float(_art_queue.size()) / _art_total

static func _images(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in ResourceLoader.list_directory(dir):   # import-aware: works in an exported build too
		if f.ends_with("/"):
			out.append_array(_images(dir + f))
		elif f.get_extension().to_lower() in ["png", "webp", "jpg"]:
			out.append(dir + f)
	return out

## SpriteFrames ("fx") from a folder of numbered frame images (the isometric_projecttile packs: 0001.png, 0003.png, ...).
static func seq(dir: String, fps := 20.0, loop := true) -> SpriteFrames:
	var key := "seq|%s|%s|%s" % [dir, fps, loop]
	if _cache.has(key):
		return _cache[key]
	var frames := SpriteFrames.new()
	frames.rename_animation("default", "fx")
	frames.set_animation_speed("fx", fps)
	frames.set_animation_loop("fx", loop)
	for i in range(1, 64, 2):
		var p := dir + "%04d.png" % i
		if not ResourceLoader.exists(p):
			break
		frames.add_frame("fx", load(p))
	_cache[key] = frames
	return frames
