shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Procedural exploding fireball billboard. `progress` runs 0 -> 1 over its life.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform vec3 core_color : source_color = vec3(1.0, 0.93, 0.72);
uniform vec3 mid_color : source_color = vec3(1.0, 0.52, 0.13);
uniform vec3 edge_color : source_color = vec3(0.80, 0.11, 0.04);
uniform float intensity = 2.6;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(13.7, 7.1);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float t = clamp(progress, 0.0, 1.0);

	// Ballistic expansion, then the ball tears apart and burns away.
	float grow = 1.0 - pow(1.0 - clamp(t / 0.52, 0.0, 1.0), 2.3);
	float radius = mix(0.20, 0.92, grow);
	float fade = 1.0 - smoothstep(0.30, 1.0, t);

	// Turbulent billows chewing at the edge from the first frame, so the ball
	// never reads as a clean disc.
	vec2 nuv = p * 2.10 + vec2(seed * 3.7, seed * 1.9);
	float n = fbm(nuv + vec2(0.0, t * 1.1));
	float n2 = fbm(nuv * 2.55 - vec2(t * 1.8, seed * 2.3));
	float ragged = radius - (0.46 + 0.20 * (1.0 - t)) * (n - 0.5) - 0.26 * (n2 - 0.5);

	float body = smoothstep(ragged, ragged - 0.24, r);
	float heat = clamp(1.0 - r / max(ragged, 0.001), 0.0, 1.0);
	heat = clamp(heat + (n2 - 0.5) * 0.65 + (n - 0.5) * 0.35 + (1.0 - t) * 0.20, 0.0, 1.0);

	vec3 col = mix(edge_color, mid_color, smoothstep(0.08, 0.50, heat));
	col = mix(col, core_color, smoothstep(0.56, 0.94, heat) * (1.0 - 0.55 * t));

	// Short warm detonation flash at the very heart.
	float flash = (1.0 - smoothstep(0.0, 0.14, t)) * smoothstep(0.55, 0.05, r) * (0.5 + 0.9 * n2);
	col += core_color * flash * 0.85;

	// Darken thin/eroded patches so the fireball has depth instead of pure glow.
	float erosion = smoothstep(0.18, 0.72, n * 0.6 + n2 * 0.4 + (1.0 - r / max(ragged, 0.001)) * 0.35);
	float a = clamp(body * fade * (0.30 + 0.70 * erosion), 0.0, 1.0);
	ALBEDO = col * intensity * (0.45 + 0.85 * body);
	ALPHA = a;
}
