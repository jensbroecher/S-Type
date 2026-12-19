shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Additive searchlight shaft drawn on a quad. The quad's bottom edge is the
// emitter (t = 0) and the beam widens and fades toward the top (t = 1).

uniform vec3 color : source_color = vec3(0.45, 0.72, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 0.5;
uniform float spread : hint_range(0.0, 1.0) = 0.85;
uniform float seed = 0.0;
// Shared background saturation (Project Settings > Shader Globals):
// keeps ships, enemies and bullets the most saturated thing on screen.
global uniform float bg_saturation;
global uniform float bg_value;
vec3 bg_desat(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(vec3(l), c, bg_saturation) * bg_value;
}


void fragment() {
	float t = 1.0 - UV.y;
	float x = (UV.x - 0.5) * 2.0;

	float w = mix(0.055, 0.20 + spread * 0.52, t);
	float profile = exp(-pow(x / w, 2.0) * 2.4);

	// Soft internal striations so the shaft reads as light in mist, not glass.
	float streak = 0.78 + 0.22 * sin(x * 5.5 + sin(t * 3.2 + seed * 9.0) * 1.8 + TIME * 0.22 + seed * 11.0);
	float along = smoothstep(0.0, 0.07, t) * pow(max(1.0 - t, 0.0), 1.45);
	float a = profile * along * streak;

	ALBEDO = color * (0.55 + a * 1.35) * intensity;
	ALPHA = clamp(a * intensity * 0.92, 0.0, 1.0);
	ALBEDO = bg_desat(ALBEDO);
}
