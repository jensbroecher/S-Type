shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Camera-facing glowing orb for boss projectiles: white-hot core, coloured
// halo and a thin bright rim so shots read clearly over the dark city.

instance uniform vec3 glow_color : source_color = vec3(1.0, 0.2, 0.6);
uniform float intensity = 1.7;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX *= s;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float core = 1.0 - smoothstep(0.12, 0.28, d);
	float body = 1.0 - smoothstep(0.30, 0.42, d);
	float rim = exp(-pow((d - 0.40) * 16.0, 2.0));
	float halo = exp(-d * d * 4.5) * (1.0 - smoothstep(0.75, 1.0, d));
	vec3 hot = mix(glow_color, vec3(1.0), 0.55);
	vec3 col = glow_color * (body * 0.9 + rim * 1.3 + halo * 0.45) + hot * core * 1.1;
	ALBEDO = col * intensity;
}
