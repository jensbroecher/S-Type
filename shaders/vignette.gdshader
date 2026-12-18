shader_type canvas_item;

// Full-screen mood pass: dark navy vignette that pulls focus toward the action,
// plus faint horizontal scanlines for a CRT / holo-display feel.

uniform vec3 tint : source_color = vec3(0.008, 0.010, 0.030);
uniform float strength : hint_range(0.0, 1.0) = 0.62;
uniform float radius : hint_range(0.0, 1.2) = 0.42;
uniform float softness : hint_range(0.05, 1.5) = 0.78;
uniform float scanline_strength : hint_range(0.0, 0.2) = 0.035;

void fragment() {
	vec2 uv = UV - vec2(0.5);
	float d = length(uv * vec2(1.0, 0.88));
	float vig = smoothstep(radius, radius + softness, d);
	float scan = 0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159265);
	float top_glow = smoothstep(0.55, 0.0, UV.y) * 0.10;
	float alpha = clamp(vig * strength + scan * scanline_strength + top_glow * 0.35, 0.0, 1.0);
	COLOR = vec4(tint, alpha);
}
