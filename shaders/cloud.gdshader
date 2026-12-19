shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded, shadows_disabled;

// Night-time neon cloud sea. Puffs are displaced and edge-softened via view
// normal, shaded dark violet with a faint moonlit crown, neon city bounce-light
// from below, and a thin backlit rim. Distant layers blend into a haze color.

uniform vec3 top_color : source_color = vec3(0.34, 0.40, 0.68);
uniform vec3 mid_color : source_color = vec3(0.085, 0.085, 0.215);
uniform vec3 deep_color : source_color = vec3(0.016, 0.018, 0.055);
uniform vec3 under_color : source_color = vec3(0.95, 0.15, 0.62);
uniform vec3 rim_color : source_color = vec3(0.10, 0.70, 1.0);
uniform vec3 haze_color : source_color = vec3(0.095, 0.065, 0.23);

uniform float density : hint_range(0.1, 1.0) = 0.74;
uniform float edge_softness : hint_range(0.5, 4.0) = 1.7;
uniform float noise_scale : hint_range(0.05, 1.5) = 0.24;
uniform float haze_amount : hint_range(0.0, 1.0) = 0.0;
uniform float under_glow : hint_range(0.0, 3.0) = 0.75;
uniform float rim_strength : hint_range(0.0, 3.0) = 0.55;
uniform float top_strength : hint_range(0.0, 2.0) = 0.75;
uniform float drift = 0.0;
// Shared background saturation (Project Settings > Shader Globals):
// keeps ships, enemies and bullets the most saturated thing on screen.
global uniform float bg_saturation;
global uniform float bg_value;
vec3 bg_desat(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(vec3(l), c, bg_saturation) * bg_value;
}


varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash3(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash3(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash3(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash3(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash3(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash3(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash3(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.05 + vec3(3.1, 1.7, 2.3);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float disp = (fbm(wp * noise_scale + vec3(TIME * 0.07, 0.0, 0.0)) - 0.5) * 0.95;
	VERTEX += NORMAL * disp;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = fbm(v_world_pos * (noise_scale * 1.45) + vec3(TIME * (0.05 + drift), 0.0, 0.0));
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float soft_edge = pow(ndv, edge_softness);
	float alpha = clamp(soft_edge * (0.42 + n * 0.98) * density, 0.0, 0.94);

	vec3 wn = normalize(v_world_normal);

	// Moonlit crown: only the upper faces pick up cool sky light.
	float up_lit = clamp(wn.y * 0.5 + 0.5 + (n - 0.5) * 0.5, 0.0, 1.0);
	vec3 col = mix(deep_color, mid_color, smoothstep(0.16, 0.60, up_lit));
	col = mix(col, top_color, smoothstep(0.66, 1.0, up_lit) * top_strength);

	// Neon city bounce from below, broken up by cloud noise. High-altitude
	// clouds sit far above the city glow, so they only catch a faint tint.
	float lowness = 1.0 - smoothstep(2.5, 12.5, v_world_pos.y);
	float down = clamp(-wn.y * 0.5 + 0.5, 0.0, 1.0);
	float under = smoothstep(0.52, 0.96, down + (n - 0.5) * 0.4);
	under *= mix(0.20, 1.0, lowness);
	col += under_color * under * under_glow * (0.45 + 0.65 * n);

	// Thin backlit rim around each puff silhouette.
	float rim = pow(1.0 - ndv, 2.4);
	vec3 rim_col = mix(rim_color, under_color, smoothstep(0.35, 0.9, under));
	col += rim_col * rim * rim_strength * (0.45 + 0.75 * n) * (0.5 + 0.5 * soft_edge);

	// Atmospheric veil flattens contrast for far layers.
	col = mix(col, haze_color * (0.85 + 0.5 * n), haze_amount);

	ALBEDO = col;
	ALPHA = alpha;
	ALBEDO = bg_desat(ALBEDO);
	EMISSION = bg_desat(EMISSION);
}
