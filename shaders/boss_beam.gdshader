shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Boss lance beam on a flat quad (UV.x along the beam, UV.y across).
// live = 0: flickering dashed warning line. live = 1: thick plasma beam.

uniform vec3 color : source_color = vec3(1.0, 0.25, 0.62);
uniform float live : hint_range(0.0, 1.0) = 0.0;
uniform float warn : hint_range(0.0, 1.0) = 1.0;
uniform float intensity = 2.4;

void fragment() {
	float y = abs(UV.y - 0.5) * 2.0;
	float start = smoothstep(0.0, 0.015, UV.x) * (1.0 - smoothstep(0.96, 1.0, UV.x));
	float dash = step(0.45, fract(UV.x * 40.0 + TIME * 6.0));
	float tele = warn * (1.0 - live) * exp(-y * y * 260.0) * (0.45 + 0.55 * dash) * (0.7 + 0.3 * sin(TIME * 40.0));
	float edge = warn * (1.0 - live) * exp(-pow((y - 0.9) * 30.0, 2.0)) * 0.35;
	float wob = 0.85 + 0.15 * sin(UV.x * 60.0 - TIME * 70.0);
	float core = live * exp(-y * y * 22.0) * wob;
	float glow = live * exp(-y * y * 3.5) * 0.55 * wob;
	vec3 col = color * (tele * 1.6 + edge + glow) + vec3(1.0, 0.92, 0.96) * core * 1.8;
	ALBEDO = col * intensity * start;
}
