shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Additive billboard particle (fire puffs): soft hot core + noisy breakup.
// Colour and alpha come from the particle color ramp via COLOR.

uniform float intensity = 2.0;
uniform float softness = 3.8;
uniform float noise_amount = 0.0;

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
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.11 + vec2(5.7, 11.3);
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
	float rr = clamp(r, 0.0, 1.0);
	float disc = smoothstep(1.0, 0.55, r);
	float core = exp(-rr * rr * softness);
	float soft = (1.0 - rr) * (1.0 - rr) * 0.55;

	float breakup = 1.0;
	if (noise_amount > 0.001) {
		float n = fbm(p * 2.3 + vec2(v_custom.x * 3.1 + v_custom.y * 7.3, v_custom.z * 5.0));
		float n2 = fbm(p * 4.1 + vec2(3.3, v_custom.x * 2.0));
		// Erode the rim into uneven puff lobes; keep the core solid.
		float lobes = 0.62 + 0.55 * n + 0.22 * (n2 - 0.5);
		breakup = mix(1.0, smoothstep(0.22, 0.78, lobes + (1.0 - rr) * 0.55), noise_amount);
	}

	float shape = (core * 0.80 + soft) * disc * breakup;
	ALBEDO = COLOR.rgb * intensity;
	ALPHA = clamp(COLOR.a * shape, 0.0, 1.0);
}
