shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Expanding shockwave ring with a thin bright front and a faint trailing halo.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform vec3 ring_color : source_color = vec3(1.0, 0.74, 0.42);
uniform vec3 hot_color : source_color = vec3(1.0, 0.97, 0.90);
uniform float intensity = 2.3;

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
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(9.1, 4.3);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float t = clamp(progress, 0.0, 1.0);

	float ring_r = mix(0.16, 0.90, 1.0 - pow(1.0 - t, 2.6));
	// Very gentle wobble keeps the wave slightly irregular without reading as a
	// drawn loop.
	float wobble = (fbm(vec2(ang * 2.2 + seed, r * 2.8 - t * 1.2)) - 0.5) * 0.040;
	float d = abs(r - ring_r - wobble);

	// Thin pressure front with a faint trailing glow; fades quickly so it reads
	// as air being pushed out rather than a solid hoop.
	float width = mix(0.026, 0.006, t);
	float front = smoothstep(width, 0.0, d);
	float halo = exp(-d * 15.0) * 0.16;
	float fade = pow(1.0 - t, 1.9) * smoothstep(0.0, 0.10, t);

	vec3 col = mix(ring_color, hot_color, smoothstep(width * 0.9, 0.0, d));
	ALBEDO = col * intensity;
	ALPHA = clamp((front + halo) * fade, 0.0, 1.0);
}
