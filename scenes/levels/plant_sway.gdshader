shader_type canvas_item;
// Plants in the wind, matched to the pack's showcase video: the canopy billows (a slow wave travels through it, so
// neighbouring clumps of leaves move opposite ways, about 4 world px each way) on top of a gentle sway of the whole
// plant, while the foot stays planted. Works on any 256 px desert prop canvas (foot at (128, 208)), whether a cell of
// props_atlas.png (desert_tileset.tres) or a loose Sprite2D, so one material serves both.

uniform float billow = 8.0;          // canvas px the leaves swing either way in the travelling wave
uniform float billow_size = 85.0;    // world px between a clump moving left and the next moving right
uniform float strength = 4.0;        // canvas px the whole plant's top sways either way
uniform float lean = 2.0;            // canvas px the top leans downwind all the time
uniform float speed = 1.0;           // 1 = the video's pace, a full billow about every 3.5 s
uniform float gust_period = 6.0;     // seconds between gusts

const float CELL = 256.0;
const float FOOT_Y = 208.0 / 256.0;

varying vec2 world;
varying vec4 tint;
varying float scale;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	scale = length(MODEL_MATRIX[0].xy);
	tint = COLOR;
}

void fragment() {
	vec2 cell = UV / (TEXTURE_PIXEL_SIZE * CELL);
	vec2 local = fract(cell);
	vec2 foot = world + (vec2(0.5, FOOT_Y) - local) * CELL * scale;   // the same for every pixel of one plant
	float phase = dot(foot, vec2(0.031, 0.047));
	float t = TIME * speed;
	float gust = 0.5 + 0.5 * sin(t * 6.2832 / gust_period - foot.x * 0.002);
	float h = clamp((FOOT_Y - local.y) / FOOT_Y, 0.0, 1.0);
	// The billow: phase from this pixel's place in the world, so it rolls through a canopy and on to the next tree.
	vec2 k = 6.2832 / billow_size * vec2(0.6, 0.9);
	float wave = 0.65 * sin(t * 1.8 + dot(world, k)) + 0.35 * sin(t * 2.9 - dot(world, k * vec2(1.7, -0.6)) + phase);
	float sway = sin(t * 1.2 + phase) * 0.7 + sin(t * 2.7 + phase * 1.7) * 0.3;
	float dx = (lean + sway * strength * (0.5 + gust)) * pow(h, 1.5) + billow * (0.6 + 0.6 * gust) * wave * h;
	vec2 uv = UV - vec2(dx * TEXTURE_PIXEL_SIZE.x, 0.0);
	float lo = floor(cell.x) * CELL * TEXTURE_PIXEL_SIZE.x;   // never sample the next atlas cell
	uv.x = clamp(uv.x, lo + 0.5 * TEXTURE_PIXEL_SIZE.x, lo + (CELL - 0.5) * TEXTURE_PIXEL_SIZE.x);
	COLOR = texture(TEXTURE, uv) * tint;
}
