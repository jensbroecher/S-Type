shader_type sky;

// Stormy neon-noir night sky. A heavy overcast deck of billowing clouds fills
// most of the dome; the horizon glows magenta/violet with a cyan break, and the
// undersides of the lowest clouds catch the light of the city.

uniform vec3 zenith_color : source_color = vec3(0.005, 0.010, 0.028);
uniform vec3 upper_color : source_color = vec3(0.018, 0.032, 0.078);
uniform vec3 cloud_dark : source_color = vec3(0.014, 0.024, 0.056);
uniform vec3 cloud_lit : source_color = vec3(0.19, 0.27, 0.45);
uniform vec3 horizon_magenta : source_color = vec3(0.40, 0.10, 0.36);
uniform vec3 horizon_violet : source_color = vec3(0.11, 0.10, 0.33);
uniform vec3 horizon_cyan : source_color = vec3(0.06, 0.29, 0.43);
uniform vec3 abyss_color : source_color = vec3(0.012, 0.020, 0.046);

uniform float cloud_cover : hint_range(0.0, 1.0) = 0.80;
uniform float cloud_speed : hint_range(0.0, 0.2) = 0.012;
uniform float horizon_glow_strength : hint_range(0.0, 2.0) = 1.0;
uniform float star_brightness : hint_range(0.0, 2.0) = 0.3;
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

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.04 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

float stars(vec2 uv, float density, float scale) {
	vec2 g = uv * scale;
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float h = hash21(cell);
	float present = step(1.0 - density, h);
	vec2 center = vec2(hash21(cell + 3.1), hash21(cell + 7.7)) * 0.7 + 0.15;
	float d = length(f - center);
	float core = smoothstep(0.075, 0.0, d);
	float twinkle = 0.72 + 0.28 * sin(TIME * (1.2 + h * 4.0) + h * 60.0);
	return present * core * twinkle * (0.45 + 0.55 * hash21(cell + 13.7));
}


void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	float az = atan(d.x, -d.z);

	if (y < 0.0) {
		float t = clamp(-y, 0.0, 1.0);
		vec3 low = mix(horizon_violet * 0.42 + horizon_magenta * 0.12, abyss_color, smoothstep(0.0, 0.30, t));
		COLOR = low;
	} else {
		float yy = y;
		float t = pow(clamp(yy * 1.35, 0.0, 1.0), 0.55);
		vec3 col = mix(upper_color, zenith_color, smoothstep(0.0, 0.9, t));

		// City glow hugging the horizon, broken into violet / magenta patches.
		float n_glow = fbm(vec2(az * 2.0 + 3.1, 1.8 + TIME * 0.0015));
		float glow_mix = smoothstep(0.36, 0.72, n_glow);
		vec3 glow_col = mix(horizon_violet, horizon_magenta, glow_mix);
		// Soft pre-cloud sky wash, then a tight band compressed onto the skyline.
		col += glow_col * exp(-yy * 6.4) * 0.42 * horizon_glow_strength;
		col += horizon_cyan * exp(-yy * 15.0) * (0.16 + 0.36 * smoothstep(0.48, 0.8, n_glow)) * horizon_glow_strength;

		// Storm deck: az / inverse-height projection compresses the clouds toward
		// the horizon and keeps the large billows overhead. The fbm is stretched
		// around the threshold so individual cloud banks and gaps read clearly.
		vec2 cuv = vec2(az * 1.55 + TIME * cloud_speed, 1.15 / (yy + 0.26) + TIME * cloud_speed * 0.2);
		float warp = fbm(cuv * 0.70 + vec2(2.7, 1.1));
		float warp2 = fbm(cuv * 0.58 + vec2(7.2, 3.3));
		vec2 wuv = cuv * 1.05 + vec2(warp * 0.95, (warp2 - 0.5) * 0.9);
		float n = fbm(wuv);
		float n2 = fbm(wuv * 2.75 + vec2(3.0 + TIME * 0.012, 8.0));
		float shape = n + (n2 - 0.5) * 0.20;

		float lo = mix(0.66, 0.36, cloud_cover);
		float cloud = smoothstep(lo - 0.035, lo + 0.10, shape);
		float thick = smoothstep(lo + 0.05, lo + 0.28, shape);
		cloud *= smoothstep(0.0, 0.040, yy);

		// Cloud shading: heavy indigo body, cool moonlit crests on the thinner
		// leading edges, and magenta / cyan city bounce on the lowest bellies.
		float underlit = exp(-yy * 5.2);
		float crest = (1.0 - thick) * cloud;
		vec3 cloud_col = mix(cloud_dark, cloud_lit, crest * 0.80 + 0.08);
		cloud_col *= 0.62 + 0.60 * (1.0 - thick);
		cloud_col += mix(horizon_violet, horizon_magenta, clamp(glow_mix * 0.7 + 0.15, 0.0, 1.0)) * underlit * (0.58 - 0.26 * thick);
		cloud_col += horizon_cyan * exp(-yy * 12.0) * (0.06 + 0.24 * smoothstep(0.5, 0.8, n2)) * (0.5 + 0.5 * crest);
		// Cool inner light catching the thin edge of each billow.
		float rim = smoothstep(lo - 0.01, lo + 0.07, shape) * (1.0 - smoothstep(lo + 0.07, lo + 0.20, shape));
		cloud_col += cloud_lit * rim * 0.52;

		float a = clamp(cloud * 0.98, 0.0, 0.98);
		col = mix(col, cloud_col, a);

		// Narrow neon glow band showing through gaps just above the skyline.
		col += glow_col * exp(-yy * 17.0) * (0.50 + 0.50 * glow_mix) * horizon_glow_strength * (1.0 - a * 0.72);

		// Sparse stars only peek through gaps in the deck.
		vec2 suv = vec2(az * 1.35, asin(clamp(yy, 0.0, 1.0)));
		float sky_fade = smoothstep(0.10, 0.36, yy);
		float s = stars(suv, 0.05, 170.0) * 1.1 + stars(suv + 3.7, 0.03, 300.0) * 0.6;
		vec3 star_col = mix(vec3(0.65, 0.80, 1.0), vec3(1.0, 0.76, 0.92), hash21(floor(suv * 11.0)));
		col += star_col * s * sky_fade * (1.0 - a) * star_brightness;

		COLOR = col;
	}
	COLOR = bg_desat(COLOR);
}
