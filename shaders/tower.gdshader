shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx, shadows_disabled;

// Procedural megastructure facade for the 3D city. Dark alloy panels, recessed
// floor seams, and thousands of tiny ribbon windows in mesh-local space.
// Most windows are unlit glass; scattered cool / warm / magenta windows glow and
// slowly flicker, with occasional large holo-screen patches. `haze_amount`
// dissolves distant facades into the violet atmospheric haze.

uniform vec3 wall_color : source_color = vec3(0.030, 0.040, 0.072);
uniform vec3 wall_alt : source_color = vec3(0.052, 0.058, 0.100);
uniform vec3 seam_color : source_color = vec3(0.007, 0.010, 0.022);
uniform vec3 haze_color : source_color = vec3(0.095, 0.070, 0.215);

uniform vec3 cool_window : source_color = vec3(0.48, 0.74, 1.0);
uniform vec3 warm_window : source_color = vec3(1.0, 0.66, 0.36);
uniform vec3 accent_magenta : source_color = vec3(1.0, 0.20, 0.60);
uniform vec3 accent_cyan : source_color = vec3(0.10, 0.80, 1.0);

uniform float haze_amount : hint_range(0.0, 1.0) = 0.34;
uniform float haze_glow : hint_range(0.0, 2.0) = 0.16;
uniform float metallic_v : hint_range(0.0, 1.0) = 0.55;
uniform float roughness_v : hint_range(0.05, 1.0) = 0.42;
uniform float window_density : hint_range(0.0, 1.0) = 0.28;
uniform float window_energy : hint_range(0.0, 8.0) = 1.5;
uniform vec2 window_grid = vec2(0.56, 0.84);
uniform float edge_rim : hint_range(0.0, 2.0) = 0.18;
uniform float screen_chance : hint_range(0.0, 0.2) = 0.032;
// Shared background saturation (Project Settings > Shader Globals):
// keeps ships, enemies and bullets the most saturated thing on screen.
global uniform float bg_saturation;
global uniform float bg_value;
vec3 bg_desat(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(vec3(l), c, bg_saturation) * bg_value;
}


varying vec3 v_local;
varying vec3 v_local_n;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_local = VERTEX;
	v_local_n = NORMAL;
}

void fragment() {
	vec3 n = normalize(v_local_n);
	vec3 an = abs(n);
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);

	if (an.y > 0.6) {
		// Rooftop / underside caps: dark plating with faint panel variation.
		float tone = 0.78 + 0.34 * hash21(floor(v_local.xz * 0.7) + 3.7);
		vec3 roof = mix(wall_color * tone, wall_alt * 0.75, step(0.78, hash21(floor(v_local.xz * 0.5) + 11.3)));
		vec3 alb = mix(roof, haze_color, haze_amount);
		ALBEDO = alb;
		METALLIC = metallic_v;
		ROUGHNESS = roughness_v + 0.14;
		EMISSION = haze_color * haze_glow * haze_amount + (accent_cyan * 0.6 + accent_magenta * 0.4) * fres * edge_rim * 0.45;
	} else {
		float u = (an.x >= an.z) ? v_local.z : v_local.x;
		float v = v_local.y;
		float side_id = (an.x >= an.z) ? sign(n.x) * 2.0 : sign(n.z) * 5.0;

		vec2 g = vec2(u / window_grid.x, v / window_grid.y);
		vec2 cell = floor(g);
		vec2 f = fract(g);
		vec2 edge = min(f, 1.0 - f);

		// Facade plating: floor lines, sporadic vertical joints, block tone.
		float seam = 1.0 - smoothstep(0.0, 0.085, edge.y);
		float joint = 1.0 - smoothstep(0.0, 0.025, edge.x);
		joint *= step(0.58, hash21(vec2(floor(g.x * 0.5), 7.0 + side_id)));
		seam = max(seam, joint);

		vec2 block_cell = floor(vec2(g.x * 0.5, g.y * 0.5));
		float h_plate = hash21(block_cell + vec2(side_id * 3.3, 5.1));
		float tone = 0.76 + 0.46 * h_plate;
		float alt = step(0.70, hash21(block_cell + vec2(17.9, side_id)));
		vec3 wall = mix(wall_color, wall_alt, alt) * tone;
		// Subtle vertical weathering / grime streaks.
		wall *= 0.88 + 0.14 * hash21(vec2(cell.x, side_id * 1.7));
		wall = mix(wall, seam_color, seam * 0.82);

		// Ribbon window aperture inside each bay.
		float wx = smoothstep(0.18, 0.25, f.x) * (1.0 - smoothstep(0.75, 0.82, f.x));
		float wy = smoothstep(0.31, 0.40, f.y) * (1.0 - smoothstep(0.62, 0.71, f.y));
		float win = wx * wy;

		// Whole floors are more often dark than lit, and lit windows cluster in
		// runs of neighbouring bays so facades read as occupied floors rather
		// than uniform confetti.
		vec2 seed = cell + vec2(side_id * 13.1, 0.0);
		float h_win = hash21(seed + 9.1);
		float floor_lit = smoothstep(0.44, 0.52, hash21(vec2(floor(g.y), side_id * 3.7 + 1.3)));
		float run = hash21(vec2(floor(g.x * 0.34) + side_id * 2.0, floor(g.y)));
		float density_local = clamp(window_density * (1.15 + 0.85 * step(0.45, run)), 0.0, 0.92);
		float lit = step(1.0 - density_local, h_win) * floor_lit;
		float bright = 0.24 + 0.86 * pow(hash21(seed + 23.4), 1.5);
		float flicker = 0.80 + 0.20 * sin(TIME * (0.7 + h_win * 4.2) + h_win * 80.0);

		float hue = hash21(seed + 31.7);
		vec3 wcol = cool_window;
		if (hue > 0.64) {
			wcol = warm_window;
		}
		if (hue > 0.90) {
			wcol = accent_magenta;
		}
		wcol = mix(wcol, vec3(1.0), 0.14 * bright);

		vec3 em = wcol * win * lit * bright * flicker * window_energy;

		// Large dim holo-screen / lit floor patches spanning several bays.
		vec2 block_id = floor(vec2(g.x * 0.26, g.y * 0.11));
		float hb = hash21(block_id + vec2(side_id * 5.0, 2.0));
		float screen_on = step(1.0 - screen_chance, hb);
		vec2 block_local = vec2((g.x * 0.26) - block_id.x, (g.y * 0.11) - block_id.y);
		float inset = smoothstep(0.05, 0.14, min(min(block_local.x, 1.0 - block_local.x), min(block_local.y, 1.0 - block_local.y)));
		float scan = 0.75 + 0.25 * sin(v_local.y * 8.0 - TIME * 1.6 + hb * 20.0);
		vec3 screen_col = mix(accent_cyan, accent_magenta, step(0.52, hash21(block_id + 8.0)));
		em += screen_col * screen_on * inset * scan * (0.065 + 0.045 * hb) * window_energy;

		// Unlit glass still reads as dark apertures.
		wall = mix(wall, seam_color * 1.3, win * (1.0 - lit) * 0.75);

		vec3 alb = mix(wall, haze_color, haze_amount);
		em *= (1.0 - haze_amount * 0.52);
		em += haze_color * haze_glow * haze_amount;
		em += (accent_cyan * 0.55 + accent_magenta * 0.45) * fres * edge_rim;

		ALBEDO = alb;
		METALLIC = metallic_v;
		ROUGHNESS = clamp(roughness_v + seam * 0.26 - win * 0.16, 0.05, 1.0);
		EMISSION = em;
	}
	ALBEDO = bg_desat(ALBEDO);
	EMISSION = bg_desat(EMISSION);
}
