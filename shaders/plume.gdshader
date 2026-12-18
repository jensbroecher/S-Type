shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled;

// Additive plasma exhaust plume. Mesh is a lathe along -X spanning x in [-1, 0]
// (0 = nozzle, -1 = tail tip); node scale.x sets the plume length.

uniform vec3 core_color : source_color = vec3(0.82, 0.97, 1.0);
uniform vec3 edge_color : source_color = vec3(0.08, 0.55, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float diamond_count : hint_range(0.0, 8.0) = 3.0;
uniform float diamond_strength : hint_range(0.0, 1.0) = 0.5;
uniform float flicker_speed : hint_range(0.0, 80.0) = 34.0;
uniform float seed = 0.0;

varying vec3 v_local;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float t = clamp(-v_local.x, 0.0, 1.0);
	float ang = atan(v_local.y, v_local.z);

	// Flowing filament noise around the plume.
	float f1 = sin(ang * 3.0 + TIME * flicker_speed * 0.55 + t * 5.0 + seed * 6.0);
	float f2 = sin(ang * 5.0 - TIME * flicker_speed * 0.42 + t * 9.0 + seed * 11.0);
	float flow = 0.74 + 0.16 * f1 * f2;
	float pulse = 0.84 + 0.16 * sin(TIME * flicker_speed + seed * 9.0 + t * 7.0);

	// Shock diamonds: periodic bright beads along the exhaust column.
	float d_phase = t * diamond_count * 6.28318 - 0.6;
	float diamond = pow(max(sin(d_phase), 0.0), 5.0);
	float shape = pow(max(1.0 - t, 0.0), 1.45);
	float fade_in = smoothstep(0.0, 0.035, t);

	// Soft falloff toward the silhouette edge so the cone shows no hard outline.
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float soft = mix(0.45, 1.0, smoothstep(0.0, 0.65, ndv));

	float body = shape * flow * pulse * fade_in * soft;
	body *= 1.0 + diamond * diamond_strength;

	vec3 col = mix(core_color, edge_color, smoothstep(0.0, 0.55, t));
	col = mix(col, core_color, diamond * 0.35 * (1.0 - t));
	ALBEDO = col * intensity;
	ALPHA = clamp(body * 0.9, 0.0, 1.0);
}
