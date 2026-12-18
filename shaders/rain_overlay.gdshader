shader_type canvas_item;

// Screen-space weather pass: three depth layers of fine slanted rain streaks,
// broken up by slow drifting density noise so it never reads as a static grid.

uniform vec3 rain_color : source_color = vec3(0.62, 0.74, 0.96);
uniform float rain_strength : hint_range(0.0, 1.0) = 0.42;
uniform float slant : hint_range(-0.6, 0.6) = 0.20;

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

float rain_layer(vec2 uv, float time, vec2 cells, float speed, float seed) {
	vec2 p = uv;
	p.x += p.y * slant;
	p *= cells;
	p.y -= time * speed * cells.y * 0.16;
	vec2 c = floor(p);
	vec2 f = fract(p);
	float h = hash21(c + seed);
	float h2 = hash21(c + seed + 7.3);
	float active = step(0.58, h2);
	float cx = mix(0.18, 0.82, h);
	float w = 0.035 + 0.030 * h2;
	float x = smoothstep(w, 0.0, abs(f.x - cx));
	float len = 0.20 + 0.42 * hash21(c + seed + 2.9);
	float y = smoothstep(0.0, 0.08, f.y) * smoothstep(len, len * 0.55, f.y);
	return x * y * active * (0.55 + 0.45 * h);
}

void fragment() {
	vec2 uv = UV;
	float r = 0.0;
	r += rain_layer(uv, TIME, vec2(56.0, 7.0), 1.55, 1.0) * 0.55;
	r += rain_layer(uv + vec2(0.37, 0.21), TIME, vec2(84.0, 9.5), 2.15, 5.0) * 0.40;
	r += rain_layer(uv + vec2(0.62, 0.47), TIME, vec2(122.0, 13.0), 2.85, 9.0) * 0.28;
	// Gusty density variation.
	r *= 0.45 + 0.55 * vnoise(uv * vec2(5.0, 2.4) + vec2(TIME * 0.07, -TIME * 0.12));
	// Slightly heavier toward the bottom / edges.
	r *= 0.72 + 0.28 * smoothstep(0.1, 0.9, uv.y);
	vec3 col = rain_color * (0.62 + 0.38 * r);
	COLOR = vec4(col, clamp(r * rain_strength, 0.0, 0.32));
}
