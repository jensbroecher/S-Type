shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Velocity-aligned ember streak: thin hot core, soft halo and bright head.
// The quad's +Y axis points along velocity (ParticleProcessMaterial align Y).

uniform float intensity = 2.6;

void fragment() {
	float across = pow(clamp(1.0 - abs(UV.x - 0.5) * 2.0, 0.0, 1.0), 2.0);
	float core = across * across;
	float halo = across * 0.28;
	// UV.y = 1 at the leading head, tapering into a long tail toward 0.
	float along = smoothstep(0.0, 0.55, UV.y) * smoothstep(1.0, 0.90, UV.y);
	float head = smoothstep(0.72, 0.92, UV.y) * smoothstep(1.0, 0.92, UV.y);
	vec3 col = COLOR.rgb * (core * (1.0 + head * 1.8) + halo) * intensity;
	ALBEDO = col;
	ALPHA = clamp((core + halo) * along * COLOR.a, 0.0, 1.0);
}
