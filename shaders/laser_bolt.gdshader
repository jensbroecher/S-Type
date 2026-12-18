shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Slim player laser bolt drawn on a camera-facing quad:
// tapered tail on the left (UV.x = 0), hot thin core, rounded bright head on the right.

uniform vec3 core_color : source_color = vec3(0.88, 0.98, 1.0);
uniform vec3 glow_color : source_color = vec3(0.14, 0.60, 1.0);
uniform float intensity = 2.9;

void fragment() {
	float y = abs(UV.y - 0.5) * 2.0;
	float x = UV.x;

	float body_mask = smoothstep(0.0, 0.24, x) * (1.0 - smoothstep(0.84, 1.0, x));
	float core = exp(-y * y * 46.0) * body_mask;
	float glow = exp(-y * y * 5.4) * smoothstep(0.0, 0.28, x) * (1.0 - smoothstep(0.78, 1.0, x));
	float head = exp(-pow((x - 0.86) * 9.0, 2.0)) * exp(-y * y * 6.0);
	float tip = exp(-y * y * 30.0) * smoothstep(0.74, 0.90, x) * (1.0 - smoothstep(0.92, 1.0, x));

	vec3 col = glow_color.rgb * (glow * 1.15 + head * 0.65)
		+ core_color.rgb * (core * 1.9 + tip * 1.3);
	float a = clamp(core * 1.15 + glow * 0.70 + head * 0.55 + tip, 0.0, 1.0);

	ALBEDO = col * intensity;
	ALPHA = a;
}
