shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Sparse night traffic on a flat two-lane street strip (PlaneMesh). Each car
// is drawn as a dark body hint with a pair of soft headlights at the front,
// a pair of red tail lights at the back and a faint wet-road glow around it.
// Distances are in world units; `ground_offset` is the terrain scroll so
// cars stay anchored to the streets while they drive.

uniform vec3 head_color : source_color = vec3(1.0, 0.92, 0.78);
uniform vec3 tail_color : source_color = vec3(1.0, 0.12, 0.10);
uniform float speed = 7.0;
uniform float spacing = 14.0;
uniform float car_length = 3.6;
uniform float lane_width = 2.5;
uniform float density : hint_range(0.0, 1.0) = 0.35;
uniform float energy = 1.6;
uniform float ground_offset = 0.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform bool along_z = false;

// Shared background saturation (Project Settings > Shader Globals).
global uniform float bg_saturation;
global uniform float bg_value;

varying vec3 v_world;

float hash11(float p) {
	return fract(sin(p * 91.7) * 43758.5453);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float dot_light(float along, float side, float a0, float s0) {
	float da = along - a0;
	float ds = abs(side) - s0;
	return exp(-da * da * 14.0 - ds * ds * 70.0);
}

void fragment() {
	float s = along_z ? v_world.z : v_world.x + ground_offset;
	float across = along_z ? UV.x : UV.y;
	float dir = across < 0.5 ? 1.0 : -1.0;
	// Lateral offset from the lane centre, in world units.
	float side = (fract(across * 2.0) - 0.5) * lane_width;

	float moving = s - dir * TIME * speed;
	float slot = floor(moving / spacing);
	float c = moving - slot * spacing;  // 0..spacing within the slot
	float h = hash11(slot * 1.37 + dir * 17.0 + (along_z ? 5.0 : 0.0));
	float exists = step(1.0 - density, h);
	float len = car_length * (0.85 + 0.4 * hash11(slot + 3.1));
	// Car occupies c in [1, 1 + len]; its front faces the travel direction.
	float rel = c - 1.0;
	float front = dir > 0.0 ? len : 0.0;
	float back = dir > 0.0 ? 0.0 : len;

	float head = dot_light(rel, side, front, 0.42);
	float tail = dot_light(rel, side, back, 0.45);
	float inside = step(0.0, rel) * step(rel, len);
	float body = inside * exp(-side * side * 3.0) * 0.06;
	float wash = exp(-pow(rel - len * 0.5, 2.0) * 0.08) * exp(-side * side * 1.2) * 0.05;

	vec3 col = head_color * head * 1.2 + tail_color * tail * 0.9
		+ vec3(0.35, 0.40, 0.55) * body + mix(head_color, tail_color, 0.4) * wash;
	col *= exists * energy * fade;
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	ALBEDO = mix(vec3(l), col, max(bg_saturation, 0.7)) * bg_value;
}
