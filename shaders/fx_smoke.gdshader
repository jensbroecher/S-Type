shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Soft volumetric smoke / vapour puff for particles. Colour + alpha come from the
// particle color ramp (COLOR); the noise erosion and top-left key light add volume.

uniform float density = 1.0;

varying vec3 v_custom;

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
		p = p * 2.05 + vec2(7.3, 3.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_custom = INSTANCE_CUSTOM.xyz;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	vec2 np = p * 2.0 + vec2(v_custom.x * 2.3, v_custom.y * 4.7);
	float n = fbm(np);
	float n2 = fbm(np * 2.2 + vec2(5.3, 1.9));

	float radius = 0.90 - 0.34 * (n - 0.5) - 0.16 * (n2 - 0.5);
	float body = smoothstep(radius, radius - 0.36, r);

	// Puffy top-left lighting: upper-left lobes catch light, belly stays dark.
	float lit = clamp(0.72 + 0.55 * (-p.y * 0.55 - p.x * 0.30) + 0.40 * (n2 - 0.5), 0.3, 1.35);
	vec3 col = COLOR.rgb * lit;

	ALBEDO = col;
	ALPHA = clamp(COLOR.a * body * density, 0.0, 1.0);
}
