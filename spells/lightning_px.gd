## Author: Trieu Lai
## LightningPx (load with preload: `const LightningPx := preload("res://spells/lightning_px.gd")`).
## The Sorcerer kit's baked lightning, made with pixelfx (https://github.com/patch-gg/pixelfx; sources and how to
## re-bake in tools/art/sorcerer/pixelfx/). Reference: Path of Exile 2's Lightning Strike, Orb of Storms and shock
## hits. The sheets are baked at the kit's 15 fps into assets/isometric_projecttile/Spells/Sorcerer/ (frames in a
## grid); this plays them on the hero sprites' art grid (1 texel = PX world px, nearest filtering).
## The parts that must follow moving points (Chain Lightning's links, Thunderstorm's beams) stay code-drawn with
## StormPx in the same palette (LightningBolt's colours are the pixelfx VOLT ramp).

const PX := 1.5                          ## world px per art px: the hero sheets play at Player.SPRITE_SCALE
const STEP := 15.0                       ## frames per second of every sheet
const ART := "res://assets/isometric_projecttile/Spells/Sorcerer/"

## name: [frame w, frame h, frames, pivot x, pivot y, columns] in art px (from the bake's meta.pixelfx; the JSON itself is not kept)
const SHEETS := {
	"lightning-strike-air": [240, 300, 28, 120, 238, 6],    ## Lightning Strike above the bodies: leader, strokes, sparks (1.8 s)
	"lightning-strike-floor": [112, 112, 28, 56, 56, 6],    ## its floor part: the sigil on the hit circle, cracks, scorch
	"zap-knot": [72, 64, 8, 36, 32, 3],                     ## a confirmed lightning hit on a foe (0.47 s), centred on the body
	"storm-orb": [80, 80, 18, 40, 40, 5],                   ## Thunderstorm's orb (loop, 1.2 s)
}

static var _tex := {}

static func sheet(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var path := ART + name + ".png"
	var tex: Texture2D
	if ResourceLoader.exists(path):
		tex = load(path)
	else:   # a fresh bake the editor has not imported yet: read the PNG itself
		tex = ImageTexture.create_from_image(Image.load_from_file(path))
	_tex[name] = tex
	return tex

## Loads every sheet now (the Sorcerer's spells call it when his kit is built), so the first cast doesn't stall.
static func warm() -> void:
	for name in SHEETS:
		sheet(name)

static func frames(name: String) -> int:
	return SHEETS[name][2]

static func length(name: String) -> float:
	return SHEETS[name][2] / STEP

## Draws frame `i` of a sheet with its pivot on `at` (art px in the canvas' space).
static func frame(c: CanvasItem, name: String, i: int, at: Vector2, tint := Color.WHITE) -> void:
	var s: Array = SHEETS[name]
	var size := Vector2(s[0], s[1])
	var f := clampi(i, 0, s[2] - 1)
	var src := Rect2(Vector2((f % s[5]) * s[0], (f / s[5]) * s[1]), size)
	c.draw_texture_rect_region(sheet(name), Rect2((at.round() - Vector2(s[3], s[4])) * PX, size * PX), src, tint)
