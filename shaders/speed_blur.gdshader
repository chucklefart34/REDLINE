shader_type canvas_item;
// Cheap radial speed blur + vignette + warm grade, applied over the 3D view.
// 6 samples; strength driven by car speed. Centre of the screen stays sharp.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.0;
uniform vec2 focus = vec2(0.5, 0.45);
uniform float vignette = 0.45;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - focus;
	float d = length(dir);
	float amt = strength * smoothstep(0.12, 0.7, d);
	vec3 c = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float t = float(i) / 5.0;
		c += textureLod(screen_tex, uv - dir * amt * t * 0.12, 0.0).rgb;
	}
	c /= 6.0;
	float v = 1.0 - vignette * smoothstep(0.35, 0.95, d * 1.25);
	c *= v;
	COLOR = vec4(c, 1.0);
}
