// Twilight sky for Lumen Terrace: lavender dusk gradient, a low warm sun,
// faint aurora ribbons and stars. Written for PrismStrike; no external assets.
shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.16, 0.12, 0.36);
uniform vec3 upper_color : source_color = vec3(0.42, 0.33, 0.70);
uniform vec3 horizon_color : source_color = vec3(0.98, 0.76, 0.84);
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.62, 0.52);
uniform vec3 ground_color : source_color = vec3(0.22, 0.18, 0.38);
uniform vec3 aurora_color_a : source_color = vec3(0.35, 1.0, 0.85);
uniform vec3 aurora_color_b : source_color = vec3(0.70, 0.45, 1.0);
uniform float aurora_strength = 0.55;
uniform float star_strength = 1.2;
uniform float energy = 1.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;

	// base gradient: warm band at the horizon, violet above, deep indigo at the top
	vec3 col = mix(horizon_color, upper_color, smoothstep(0.0, 0.28, h));
	col = mix(col, zenith_color, smoothstep(0.25, 0.9, h));

	// warm glow around the low sun, stretched along the horizon
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 0.2, 1.0);
	float sd = max(dot(d, sun), 0.0);
	float band = exp(-abs(h) * 7.0);
	col += sun_glow_color * (pow(sd, 6.0) * 0.55 + pow(sd, 64.0) * 1.2) * mix(0.4, 1.0, band);
	col += vec3(1.0, 0.92, 0.85) * smoothstep(0.9993, 0.9998, sd) * 6.0;

	if (h > 0.0) {
		// aurora: two soft ribbons that wave across the upper sky
		vec2 uv = d.xz / (h + 0.25);
		float t = TIME * 0.02;
		float wave = sin(uv.x * 1.3 + noise(uv * 0.8 + t) * 3.0) * 0.35;
		float rib = exp(-pow((uv.y - 0.6 + wave) * 2.2, 2.0));
		rib += 0.6 * exp(-pow((uv.y + 0.5 - wave * 0.7) * 3.0, 2.0));
		float streak = noise(vec2(uv.x * 9.0, t * 3.0)) * 0.6 + 0.4;
		float fade = smoothstep(0.08, 0.35, h) * (1.0 - smoothstep(0.75, 1.0, h));
		vec3 ac = mix(aurora_color_a, aurora_color_b, noise(uv * 0.5 + 3.0));
		col += ac * rib * streak * fade * aurora_strength;

		// stars, fading out towards the bright horizon
		vec2 sp = d.xz / (h + 1.0) * 300.0;
		float s = hash(floor(sp));
		float twinkle = 0.7 + 0.3 * sin(TIME * 2.0 + s * 40.0);
		float star = step(0.9965, s) * smoothstep(0.35, 0.05, length(fract(sp) - 0.5));
		col += vec3(0.9, 0.9, 1.0) * star * twinkle * star_strength * smoothstep(0.15, 0.6, h);
	} else {
		// below the horizon: city haze fading into a dark violet floor
		col = mix(horizon_color * 0.8, ground_color, smoothstep(0.0, 0.25, -h));
	}

	COLOR = col * energy;
}
