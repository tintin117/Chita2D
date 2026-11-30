## Author: Trieu Lai
## FirePx (load with preload: `const FirePx := preload("res://spells/fire_px.gd")`).
## The Mage kit's pixel fire, made with pixelfx (https://github.com/patch-gg/pixelfx; sources and how to re-bake in
## tools/art/mage/pixelfx/). Reference: Path of Exile 2's Fireball, ignited ground and meteors. The sheets are baked
## at the kit's 15 fps into assets/isometric_projecttile/Spells/Mage/ (frames in a grid); this plays
## them on the hero sprites' art grid (1 texel = PX world px, the project's nearest filtering).

const StormPx := preload("res://spells/storm_px.gd")
const PX := StormPx.PX
const STEP := 15.0                       ## frames per second of every sheet
const ART := "res://assets/isometric_projecttile/Spells/Mage/"

## name: [frame w, frame h, frames, pivot x, pivot y, columns] in art px (from the bake's meta.pixelfx; the JSON itself is not kept)
const SHEETS := {
	"fireball": [136, 56, 18, 112, 28, 3],          ## pixelfx fire/fireball: the orb in flight (loop), faces right
	"fire-orb-burst": [150, 120, 13, 75, 78, 4],    ## the orb landing (0.8 s)
	"burn-hit": [56, 72, 10, 28, 64, 4],            ## a confirmed hit on a foe (0.6 s), pivot at the feet
	"kindle": [12, 18, 12, 6, 16, 5],               ## one Kindling stack (loop)
	"ember-field": [212, 236, 62, 106, 128, 9],     ## the whole Ember Field (4.1 s): erupts at 0.6 s
	"meteor": [304, 344, 54, 164, 214, 8],          ## the whole Meteor (3.5 s): lands at 1.0 s
}

const ORB_IMPACT := "fire_orb"
const FIELD_IMPACT := "ember_field"
const METEOR_IMPACT := "meteor"
const IMPACTS := [ORB_IMPACT, FIELD_IMPACT, METEOR_IMPACT]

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

## Loads every sheet now. The Mage's spells call it when his kit is built, so the first Meteor or Ember Field
## doesn't stall on loading a big texture in the middle of a fight. Cheap after the first call.
static func warm() -> void:
	for name in SHEETS:
		sheet(name)

static func frames(name: String) -> int:
	return SHEETS[name][2]

## Draws frame `i` of a sheet with its pivot on `at` (art px in the canvas' space).
static func frame(c: CanvasItem, name: String, i: int, at: Vector2, tint := Color.WHITE) -> void:
	var s: Array = SHEETS[name]
	var size := Vector2(s[0], s[1])
	var f := clampi(i, 0, s[2] - 1)
	var src := Rect2(Vector2((f % s[5]) * s[0], (f / s[5]) * s[1]), size)
	c.draw_texture_rect_region(sheet(name), Rect2((at.round() - Vector2(s[3], s[4])) * PX, size * PX), src, tint)
