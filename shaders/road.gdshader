shader_type spatial;
// Expressway asphalt with procedural lane markings.
// UV.x: 0..1 across the full deck (shoulder to shoulder). UV.y: metres along the road.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float deck_width = 14.0;
uniform float road_width = 11.0;
uniform float lanes = 3.0;
uniform vec3 line_color : source_color = vec3(0.78, 0.76, 0.70);
uniform vec3 edge_color : source_color = vec3(0.80, 0.66, 0.30);
uniform float wet = 0.35;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float band(float x, float c, float w) {
	return 1.0 - smoothstep(w * 0.5, w * 0.5 + 0.03, abs(x - c));
}

void fragment() {
	float n1 = texture(noise_tex, wpos.xz * 0.09).r;
	float n2 = texture(noise_tex, wpos.xz * 0.9).r;
	float n3 = texture(noise_tex, wpos.xz * 0.013).r;
	vec3 asphalt = mix(vec3(0.045, 0.043, 0.042), vec3(0.12, 0.115, 0.11), n2 * 0.7 + n1 * 0.3);
	asphalt *= mix(0.75, 1.1, n3);
	float x = (UV.x - 0.5) * deck_width;
	float half_road = road_width * 0.5;
	float mark = 0.0;
	float edge = band(x, -half_road + 0.25, 0.18) + band(x, half_road - 0.25, 0.18);
	float lane_w = road_width / lanes;
	float dash = step(fract(UV.y / 12.0), 0.4);
	for (int i = 1; i < 3; i++) {
		float lx = -half_road + lane_w * float(i);
		mark += band(x, lx, 0.14) * dash;
	}
	// Worn paint: break up the lines with noise.
	float wear = smoothstep(0.25, 0.6, n2 + 0.25);
	mark *= wear;
	edge *= wear;
	float shoulder = step(half_road, abs(x));
	asphalt *= mix(1.0, 0.8, shoulder);
	vec3 col = mix(asphalt, line_color, clamp(mark, 0.0, 1.0));
	col = mix(col, edge_color, clamp(edge, 0.0, 1.0));
	// Standing water: puddles in the low spots (large-scale noise) once the road is soaked.
	float puddle = smoothstep(0.55, 0.62, n3 * 0.7 + n1 * 0.3) * smoothstep(0.6, 1.0, wet);
	puddle *= 1.0 - shoulder * 0.5;
	col *= mix(1.0, 0.45, smoothstep(0.4, 1.0, wet));   // wet asphalt is darker
	col = mix(col, vec3(0.02, 0.022, 0.025), puddle * 0.8);
	ALBEDO = col;
	float paint = clamp(mark + edge, 0.0, 1.0);
	float rough = mix(mix(0.92, 0.55, wet * (1.0 - n1)), 0.5, paint);
	rough = mix(rough, 0.34 + n2 * 0.2, smoothstep(0.6, 1.0, wet) * 0.8);
	ROUGHNESS = mix(rough, 0.16, puddle);
	SPECULAR = 0.5;
}
