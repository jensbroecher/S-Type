shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Charged plasma orb: pulsing halo, rotating energy swirl and bright ring
// around the solid sphere core.

uniform vec3 core_color : source_color = vec3(0.60, 0.96, 1.0);
uniform vec3 glow_color : source_color = vec3(0.10, 0.50, 1.0);
uniform float intensity = 2.6;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);

	float pulse = 0.5 + 0.5 * sin(TIME * 17.0 + r * 8.0);
	float swirl = 0.5 + 0.5 * sin(ang * 3.0 + TIME * 13.0 - r * 7.5);
	float swirl2 = 0.5 + 0.5 * sin(ang * -2.0 + TIME * -9.0 + r * 5.0);

	float halo = exp(-r * r * 3.4) * (0.86 + 0.16 * pulse);
	float ring = exp(-pow((r - 0.44 - 0.035 * (swirl - 0.5)) * 15.0, 2.0)) * (0.45 + 0.35 * swirl);
	float haze = smoothstep(1.0, 0.25, r) * (0.22 + 0.20 * swirl2);

	vec3 col = glow_color.rgb * (halo + ring * 0.9 + haze * 0.45)
		+ core_color.rgb * ring * swirl * 0.55;
	float a = clamp(halo * 0.72 + ring * 0.60 + haze * 0.38, 0.0, 1.0);

	ALBEDO = col * intensity;
	ALPHA = a;
}
