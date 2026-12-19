shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Wide additive glow band used as volumetric horizon haze between parallax layers.

uniform vec3 color_a : source_color = vec3(0.90, 0.12, 0.55);
uniform vec3 color_b : source_color = vec3(0.08, 0.50, 0.85);
uniform float intensity : hint_range(0.0, 3.0) = 0.5;
uniform float band_height : hint_range(0.5, 12.0) = 4.5;
uniform float vertical_offset : hint_range(-1.0, 1.0) = -0.05;
uniform float noise_scale = 3.0;
// Shared background saturation (Project Settings > Shader Globals):
// keeps ships, enemies and bullets the most saturated thing on screen.
global uniform float bg_saturation;
global uniform float bg_value;
vec3 bg_desat(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(vec3(l), c, bg_saturation) * bg_value;
}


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

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float y = (p.y - vertical_offset) * band_height;
	float band = exp(-y * y * 0.9);
	// Soft fade on all four edges so the quad never shows a hard border when
	// the camera sees it from an unusual angle (boss intro shots).
	float sides = smoothstep(1.0, 0.55, abs(p.x)) * smoothstep(1.0, 0.55, abs(p.y));
	float sway = 0.62 + 0.38 * sin(p.x * 2.6 + 0.8) * sin(p.x * 5.3 - 0.4);
	float billow = 0.55 + 0.45 * vnoise(vec2(p.x * noise_scale * 2.0 + TIME * 0.012, p.y * noise_scale * 2.0));
	vec3 c = mix(color_a, color_b, smoothstep(-0.45, 0.65, p.x + 0.28 * sin(p.x * 3.4 + TIME * 0.02)));
	ALBEDO = c * band * sides * sway * billow * intensity;
	ALPHA = 1.0;
	ALBEDO = bg_desat(ALBEDO);
}
