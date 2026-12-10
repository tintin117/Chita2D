class_name UiTone extends RefCounted
## The prototype's little synthesized UI sounds (square / saw / triangle blips), so menus have feedback without audio files.

const RATE := 22050
static var enabled := true
static var volume := 1.0

static func tone(freq: float, dur := 0.06, wave := "square", vol := 0.08, slide := 0.0, delay := 0.0) -> void:
	if not enabled:
		return
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null:
		return
	if delay > 0.0:
		loop.create_timer(delay).timeout.connect(tone.bind(freq, dur, wave, vol, slide, 0.0))
		return
	var n := int((dur + 0.02) * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := clampf(t / dur, 0.0, 1.0)
		var f := freq
		if slide != 0.0:
			f = freq * pow(maxf(40.0, freq + slide) / freq, k)
		phase += f / RATE
		var p := phase - floorf(phase)
		var s := 0.0
		match wave:
			"square": s = 1.0 if p < 0.5 else -1.0
			"sawtooth": s = p * 2.0 - 1.0
			_: s = 1.0 - 4.0 * absf(p - 0.5)
		var env := pow(0.0001, k) if t <= dur else 0.0
		var v := int(clampf(s * env * vol * volume * 3.0, -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	var player := AudioStreamPlayer.new()
	player.stream = w
	if AudioServer.get_bus_index("SFX") != -1:
		player.bus = "SFX"
	loop.root.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

static func hover() -> void: tone(880, 0.03, "square", 0.03)
static func click() -> void: tone(220, 0.08, "square", 0.08, -120)
static func ok() -> void:
	tone(523, 0.07)
	tone(659, 0.07, "square", 0.08, 0, 0.07)
	tone(784, 0.12, "square", 0.08, 0, 0.14)
static func no() -> void:
	tone(160, 0.12, "sawtooth", 0.07)
	tone(120, 0.14, "sawtooth", 0.07, 0, 0.1)
static func choose(i: int) -> void: tone(330 + i * 110, 0.12, "triangle", 0.06, 180)
