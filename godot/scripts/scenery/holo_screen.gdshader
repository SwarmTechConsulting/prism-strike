shader_type spatial;
// Holographic billboard: a procedural animated advert (gradient field, drifting
// stripes, a pulsing prism logo, equaliser bars, scanlines and the odd glitch).
// `style` picks a layout so neighbouring screens differ.
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

#include "res://scripts/scenery/noise.gdshaderinc"

uniform vec3 color_a : source_color = vec3(0.37, 0.94, 1.0);
uniform vec3 color_b : source_color = vec3(1.0, 0.42, 0.84);
uniform float energy = 2.2;
uniform int style = 0;
uniform float seed = 0.0;
uniform float aspect = 2.0;  // width / height
uniform float alpha = 0.92;

float tri(vec2 p, float r) {
	const float k = 1.7320508;
	p.x = abs(p.x) - r;
	p.y = p.y + r / k;
	if (p.x + k * p.y > 0.0) {
		p = vec2(p.x - k * p.y, -k * p.x - p.y) / 2.0;
	}
	p.x -= clamp(p.x, -2.0 * r, 0.0);
	return -length(p) * sign(p.y);
}

void fragment() {
	float t = TIME + seed * 17.0;
	vec2 uv = UV;
	// glitch: rare horizontal tears
	float g = step(0.985, sk_noise(vec3(floor(t * 6.0), seed, 0.0)));
	uv.x += g * (sk_noise(vec3(uv.y * 30.0, t * 20.0, seed)) - 0.5) * 0.08;
	vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
	vec3 col = mix(color_a, color_b, smoothstep(-0.6, 0.6, p.x * 0.6 + sin(t * 0.4) * 0.3)) * 0.25;
	// drifting diagonal stripes
	col += mix(color_a, color_b, 0.5) * 0.12 * step(0.5, fract((p.x + p.y) * 4.0 - t * 0.3));
	if (style == 0) {
		// logo advert: pulsing prism with a ring of light
		float d = tri(vec2(p.x, -p.y + 0.05), 0.28 + 0.02 * sin(t * 2.0));
		col += color_a * (1.0 - smoothstep(0.0, 0.03, abs(d))) * 1.4;
		col += color_b * (1.0 - smoothstep(-0.2, 0.0, d)) * 0.35;
		float sweep = smoothstep(0.08, 0.0, abs(fract(p.x * 0.5 - t * 0.25) - 0.5));
		col += vec3(1.0) * sweep * 0.25 * (1.0 - smoothstep(-0.02, 0.0, d));
	} else if (style == 1) {
		// match stats: equaliser bars over a horizon line
		float cols = 24.0;
		float i = floor(uv.x * cols);
		float h = 0.15 + 0.65 * sk_noise(vec3(i * 0.7, t * 1.6, seed));
		float bar = step(1.0 - uv.y, h) * step(0.15, fract(uv.x * cols));
		col += mix(color_a, color_b, 1.0 - uv.y) * bar * 0.9;
		col += color_a * (1.0 - smoothstep(0.0, 0.01, abs(uv.y - 0.86))) * 0.8;
	} else {
		// waves: layered sine lines rolling across
		for (int k = 0; k < 4; k++) {
			float fk = float(k);
			float y = 0.5 + sin(p.x * (2.0 + fk) + t * (0.8 + fk * 0.3) + fk) * (0.12 + fk * 0.03);
			col += mix(color_a, color_b, fk / 3.0) * (1.0 - smoothstep(0.0, 0.018, abs(uv.y - y))) * 0.9;
		}
	}
	// frame, scanlines and flicker
	vec2 e = min(uv, 1.0 - uv) * vec2(aspect, 1.0);
	col += color_a * (1.0 - smoothstep(0.0, 0.015, min(e.x, e.y))) * 1.2;
	col *= 0.86 + 0.14 * sin(uv.y * 340.0 + t * 8.0);
	col *= 0.94 + 0.06 * sk_noise(vec3(t * 9.0, seed, 1.0));
	ALBEDO = col * energy;
	ALPHA = alpha;
}
