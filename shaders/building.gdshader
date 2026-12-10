shader_type spatial;
// Night-time city blocks: dark concrete with a world-space grid of windows,
// some lit warm, some cool. Works on any box size, so one MultiMesh covers a whole skyline.

uniform vec3 wall_color : source_color = vec3(0.09, 0.1, 0.12);
uniform float lit_ratio = 0.28;
uniform float floor_h = 3.4;
uniform float window_w = 2.6;
uniform float glow = 2.2;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 col = wall_color;
	vec3 em = vec3(0.0);
	if (abs(wnormal.y) < 0.5) {
		float u = abs(wnormal.x) > 0.5 ? wpos.z : wpos.x;
		vec2 cell = vec2(floor(u / window_w), floor(wpos.y / floor_h));
		vec2 f = vec2(fract(u / window_w), fract(wpos.y / floor_h));
		float win = step(0.18, f.x) * step(f.x, 0.82) * step(0.3, f.y) * step(f.y, 0.78);
		float h = hash(cell + floor(wpos.xz / 40.0));
		float lit = step(1.0 - lit_ratio, h);
		vec3 warm = vec3(1.0, 0.68, 0.32);
		vec3 cool = vec3(0.55, 0.75, 0.9);
		vec3 wc = mix(warm, cool, step(0.8, hash(cell * 1.7)));
		em = wc * win * lit * glow * (0.6 + 0.4 * hash(cell * 3.1));
		col = mix(col, vec3(0.03, 0.035, 0.04), win);
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
	EMISSION = em;
}
