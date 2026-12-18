shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// Tinted cyberpunk canopy glass: near-black smoked core with a sharp neon
// fresnel sheen that catches the skyline glow, plus a subtle inner instrument glow.

uniform vec3 glass_color : source_color = vec3(0.015, 0.03, 0.07);
uniform vec3 glow_color : source_color = vec3(0.10, 0.80, 1.0);
uniform vec3 flash_color : source_color = vec3(1.0, 0.72, 0.42);
uniform float glow_strength : hint_range(0.0, 4.0) = 0.95;
uniform float sheen_power : hint_range(0.5, 8.0) = 2.3;
uniform float inner_glow : hint_range(0.0, 1.0) = 0.10;
uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndv, sheen_power);
	float hotspot = smoothstep(0.55, 1.0, fres);

	ALBEDO = glass_color;
	METALLIC = 0.55;
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.03;

	vec3 em = mix(glow_color * inner_glow, glow_color * 1.35, fres * 0.85);
	em += vec3(1.0) * hotspot * 0.22 * glow_strength;
	EMISSION = em * glow_strength + flash_color * flash * 2.6;
}
