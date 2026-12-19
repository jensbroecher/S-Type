shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Drifting ground-mist / haze billboard. 2D fbm billows with soft edges on all
// four sides; stacked at different depths it gives the city a volumetric haze
// that catches the violet / magenta / cyan glow of the skyline.

uniform vec3 color_a : source_color = vec3(0.22, 0.26, 0.52);
uniform vec3 color_b : source_color = vec3(0.52, 0.22, 0.56);
uniform float density : hint_range(0.0, 1.0) = 0.42;
uniform float noise_scale = 2.2;
uniform float drift_speed = 0.025;
uniform float seed = 0.0;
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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(13.1, 7.7);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = UV;
	float t = TIME * drift_speed;
	float n = fbm(vec2(p.x * noise_scale * 1.7 + t + seed * 7.3, p.y * noise_scale * 1.15 - t * 0.35 + seed * 2.1));
	float n2 = fbm(vec2(p.x * noise_scale * 3.5 - t * 0.6, p.y * noise_scale * 2.2 + seed * 5.0));

	float yfade = smoothstep(0.0, 0.30, p.y) * smoothstep(1.0, 0.60, p.y);
	float xfade = smoothstep(0.0, 0.20, p.x) * smoothstep(1.0, 0.80, p.x);
	float mask = yfade * xfade;

	float a = smoothstep(0.30, 0.64, n * 0.72 + n2 * 0.28) * mask * density * 2.1;
	vec3 c = mix(color_a, color_b, clamp(smoothstep(0.32, 0.72, n + (p.x - 0.5) * 0.22 + seed * 0.17), 0.0, 1.0));
	c += color_b * 0.10 * n2;

	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 0.82);
	ALBEDO = bg_desat(ALBEDO);
}
