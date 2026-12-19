shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

// Procedural holographic signage. The quad is divided into a glyph grid; each
// cell draws a pseudo-ideogram assembled from randomized strokes, wrapped in a
// double neon frame with scanlines and a slow electrical flicker. No font
// textures are required, and it works at any sign size.

uniform vec3 color : source_color = vec3(0.10, 0.80, 1.0);
uniform vec2 glyph_grid = vec2(1.0, 4.0);
uniform float glow : hint_range(0.2, 5.0) = 1.8;
uniform float seed = 0.0;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.35;
// Shared background saturation (Project Settings > Shader Globals):
// keeps ships, enemies and bullets the most saturated thing on screen.
global uniform float bg_saturation;
global uniform float bg_value;
vec3 bg_desat(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(vec3(l), c, bg_saturation) * bg_value;
}


float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float hash11(float n) {
	return fract(sin(n * 127.1 + seed * 31.7) * 43758.5453);
}

float sd_box(vec2 p, vec2 b) {
	vec2 d = abs(p) - b;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float glyph(vec2 p, float id) {
	float d = 1e5;
	// Top / bottom horizontal bars.
	float top_y = (hash11(id + 1.0) > 0.5) ? 0.48 : -0.48;
	d = min(d, sd_box(p - vec2(0.0, top_y), vec2(0.56, 0.085)));
	if (hash11(id + 2.0) > 0.20) {
		d = min(d, sd_box(p - vec2(0.0, top_y * 0.18), vec2(0.45, 0.08)));
	}
	if (hash11(id + 3.0) > 0.52) {
		d = min(d, sd_box(p - vec2(0.0, -top_y), vec2(0.52, 0.08)));
	}
	// Central vertical stroke.
	if (hash11(id + 4.0) > 0.26) {
		float vx = mix(-0.10, 0.10, hash11(id + 5.0));
		d = min(d, sd_box(p - vec2(vx, 0.0), vec2(0.085, 0.58)));
	}
	// Outer side stroke.
	if (hash11(id + 6.0) > 0.26) {
		float sx = (hash11(id + 7.0) > 0.5) ? 0.45 : -0.45;
		d = min(d, sd_box(p - vec2(sx, 0.04), vec2(0.075, 0.46)));
	}
	// Slanted cross stroke for variety.
	float ang = mix(-0.78, 0.78, step(0.5, hash11(id + 8.0)));
	vec2 sp = vec2(0.0, -0.08 * hash11(id + 9.0));
	vec2 q = p - sp;
	vec2 r = vec2(q.x * cos(ang) - q.y * sin(ang), q.x * sin(ang) + q.y * cos(ang));
	if (hash11(id + 10.0) > 0.34) {
		d = min(d, sd_box(r, vec2(0.42, 0.072)));
	}
	return smoothstep(0.055, -0.045, d);
}

void fragment() {
	vec2 uv = UV;
	vec2 cell_size = vec2(1.0 / glyph_grid.x, 1.0 / glyph_grid.y);
	vec2 guv = uv / cell_size;
	vec2 cell = floor(guv) + vec2(seed * 17.0, seed * 5.0);
	vec2 f = fract(guv);
	vec2 p = (f - 0.5) * 2.0;

	float h_cell = hash21(cell + 3.3);
	float g = glyph(p, 10.0 + floor(h_cell * 900.0));
	// Keep glyphs inside their cells with a small margin.
	g *= smoothstep(0.0, 0.14, f.x) * smoothstep(1.0, 0.86, f.x) * smoothstep(0.0, 0.14, f.y) * smoothstep(1.0, 0.86, f.y);

	// Double frame around the whole sign.
	float e = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	float frame_outer = 1.0 - smoothstep(0.016, 0.028, e);
	float frame_inner = smoothstep(0.042, 0.048, e) * (1.0 - smoothstep(0.056, 0.064, e));
	float frame = max(frame_outer, frame_inner * 0.75);

	// Scanlines + flicker.
	float scan = 0.86 + 0.14 * sin(uv.y * (glyph_grid.y * 42.0) - TIME * 2.4 + seed * 3.0);
	float slow = 0.90 + 0.10 * sin(TIME * (1.1 + h_cell * 1.7) + h_cell * 23.0);
	float glitch_step = step(0.965, hash21(vec2(floor(TIME * 9.0), cell.x + seed * 7.0)));
	float glitch = 1.0 - glitch_step * flicker_amount * 0.55 * smoothstep(0.55, 0.95, uv.y);
	float live = slow * glitch;

	// Faint interior glow wash and dark tinted backing panel.
	float wash = 0.06 + 0.05 * sin(uv.x * 6.0 + uv.y * 2.0 + TIME * 0.6);
	vec3 base = vec3(0.006, 0.012, 0.028) + color * wash;

	vec3 col = base + color * (g * 1.55 + frame * 1.25) * scan * live * glow;
	col += vec3(1.0) * g * 0.14 * live * glow;

	ALBEDO = col;
	ALBEDO = bg_desat(ALBEDO);
	EMISSION = bg_desat(EMISSION);
}
