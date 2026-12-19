shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Top-down drifting cloud/mist layer laid flat between the tower tops.
// Noise is sampled in world XZ (+ the terrain scroll offset), so the layer
// stays seamless while the city slides underneath and reads as volumetric
// haze when several layers are stacked at different heights.

uniform vec3 color_a : source_color = vec3(0.10, 0.12, 0.30);
uniform vec3 color_b : source_color = vec3(0.42, 0.14, 0.46);
uniform float density : hint_range(0.0, 1.0) = 0.5;
uniform float coverage : hint_range(0.0, 1.0) = 0.45;
uniform float noise_scale = 0.03;
uniform float drift = 0.6;
uniform vec2 scroll = vec2(0.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
// Shared background saturation (Project Settings > Shader Globals):
// keeps ships, enemies and bullets the most saturated thing on screen.
global uniform float bg_saturation;
global uniform float bg_value;
vec3 bg_desat(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(vec3(l), c, bg_saturation) * bg_value;
}


varying vec3 v_world;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(13.1, 7.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (v_world.xz + scroll) * noise_scale + vec2(seed * 17.0, seed * 5.0);
	float t = TIME * 0.02 * drift;
	float n = fbm(p + vec2(t, -t * 0.6));
	float n2 = fbm(p * 2.4 - vec2(t * 1.8, t * 0.4));
	float m = n * 0.72 + n2 * 0.28;
	float lo = mix(0.75, 0.25, coverage);
	float a = smoothstep(lo, lo + 0.32, m) * density;
	vec2 e = min(UV, 1.0 - UV);
	a *= smoothstep(0.0, 0.10, e.x) * smoothstep(0.0, 0.10, e.y);
	vec3 c = mix(color_a, color_b, smoothstep(0.30, 0.80, n2));
	c *= 0.85 + 0.35 * smoothstep(0.5, 0.9, m);
	ALBEDO = c;
	ALPHA = clamp(a * fade, 0.0, 0.88);
	ALBEDO = bg_desat(ALBEDO);
}
