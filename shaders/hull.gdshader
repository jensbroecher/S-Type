shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// Procedural armored hull plating: staggered panels in mesh-local space (no UVs
// needed), crisp recessed seams, per-panel tone variation, brushed micro-grain,
// a view-dependent neon fresnel rim, and a hit/charge flash hook.

uniform vec3 base_color : source_color = vec3(0.24, 0.27, 0.38);
uniform vec3 seam_color : source_color = vec3(0.025, 0.028, 0.05);
uniform vec3 rim_color : source_color = vec3(0.12, 0.78, 1.0);
uniform vec3 flash_color : source_color = vec3(1.0, 0.72, 0.42);
uniform vec3 detail_color : source_color = vec3(0.40, 0.46, 0.62);

uniform float panel_scale : hint_range(0.2, 8.0) = 1.25;
uniform float seam_width : hint_range(0.005, 0.2) = 0.05;
uniform float seam_depth : hint_range(0.0, 1.0) = 0.88;
uniform float metallic_v : hint_range(0.0, 1.0) = 0.68;
uniform float roughness_v : hint_range(0.05, 1.0) = 0.36;
uniform float detail_strength : hint_range(0.0, 1.0) = 1.0;
uniform float rim_strength : hint_range(0.0, 3.0) = 0.42;
uniform float rim_power : hint_range(0.5, 8.0) = 3.4;
uniform float clearcoat_v : hint_range(0.0, 1.0) = 0.35;
uniform float flash : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_local;
varying vec3 v_local_n;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_local = VERTEX;
	v_local_n = NORMAL;
}

void fragment() {
	vec3 n = normalize(v_local_n);
	vec3 an = abs(n);

	// Pick the projection plane from the face's dominant local axis.
	vec2 p;
	float axis_id;
	if (an.y >= an.x && an.y >= an.z) {
		p = v_local.xz;
		axis_id = 1.0;
	} else if (an.x >= an.z) {
		p = v_local.zy;
		axis_id = 2.0;
	} else {
		p = v_local.xy;
		axis_id = 3.0;
	}

	float tone_scale = mix(0.55, 1.0, smoothstep(0.1, 0.9, abs(n.y)) * 0.4 + 0.6);
	vec2 g = p * panel_scale;
	float row = floor(g.y);
	float row_shift = hash21(vec2(row, axis_id * 7.0));
	g.x += step(0.5, row_shift) * 0.5;
	// Slightly irregular plate lengths keep it from looking like a brick wall.
	vec2 cell = floor(g);
	vec2 f = fract(g);
	vec2 edge = min(f, 1.0 - f);

	float seam_w = seam_width * (0.7 + 0.6 * hash21(cell + 5.3));
	float seam = 1.0 - smoothstep(0.0, seam_w, min(edge.x, edge.y));
	// Thin outer highlight just next to the seam groove (bevel catch-light).
	float bevel = (1.0 - smoothstep(seam_w, seam_w * 2.1, min(edge.x, edge.y))) * (1.0 - seam);

	vec2 seed = cell + vec2(axis_id * 19.7, row_shift * 31.3);
	float h = hash21(seed);
	float h2 = hash21(seed + 41.7);

	// Brushed directional micro-grain.
	float grain = sin(p.x * 23.0 + sin(p.y * 7.0 + h * 4.0) * 1.7) * 0.5 + 0.5;
	grain = mix(grain, 0.5, 0.35);

	vec3 col = base_color * (0.78 + 0.40 * h) * tone_scale;
	col *= 0.93 + 0.07 * grain;

	// Occasional bare-metal or darker tech plates.
	float alt_plate = step(0.84, h2) * detail_strength;
	col = mix(col, mix(base_color, detail_color, 0.72) * 0.80, alt_plate * 0.75);
	float dark_plate = step(0.90, h) * (1.0 - step(0.84, h2)) * detail_strength;
	col = mix(col, base_color * 0.48, dark_plate * 0.7);

	// Vent slats on a few dark plates.
	float slats = step(0.90, h) * step(0.5, h2) * detail_strength;
	float slat_lines = smoothstep(0.55, 0.9, 0.5 + 0.5 * sin(f.y * 28.0));
	col = mix(col, seam_color * 1.5, slats * slat_lines * 0.55);

	col = mix(col, seam_color, seam * seam_depth);
	col += vec3(0.55, 0.62, 0.78) * bevel * 0.075;

	float rough = clamp(roughness_v + seam * 0.32 + (h - 0.5) * 0.20 - grain * 0.05 + alt_plate * 0.08, 0.06, 1.0);
	ALBEDO = col;
	METALLIC = clamp(metallic_v - seam * 0.45 + alt_plate * 0.22, 0.0, 1.0);
	ROUGHNESS = rough;
	CLEARCOAT = clearcoat_v * (1.0 - seam) * (1.0 - alt_plate * 0.5);
	CLEARCOAT_ROUGHNESS = 0.14;

	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndv, rim_power);
	float rim = fres * rim_strength * (0.65 + 0.35 * (1.0 - seam));
	EMISSION = rim_color * rim + flash_color * flash * 2.6;
}
