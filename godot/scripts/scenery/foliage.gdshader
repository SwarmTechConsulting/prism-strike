shader_type spatial;
// Stylised foliage clumps (shrubs and tree canopies): puffy noise-displaced
// spheres, a dark-to-light gradient up the clump, light through the leaves and a
// sway in the wind that grows with height above the clump's root. Optional
// glowing blossoms (bloom_color) that read at night.
render_mode cull_back, depth_draw_opaque;

#include "res://scripts/scenery/noise.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.12, 0.38, 0.32);
uniform vec3 top_color : source_color = vec3(0.55, 0.86, 0.62);
uniform vec3 bloom_color : source_color = vec3(1.0, 0.7, 0.9);
uniform float bloom_amount = 0.0;  // 0 = leaves only
uniform float bloom_glow = 0.0;
uniform float fluff = 0.16;  // noise displacement, metres
uniform float sway = 0.05;  // wind bend per metre of height
uniform float root_y = 0.0;  // model-space height of the clump's root (no sway below)
uniform float top_y = 1.0;  // model-space height where the gradient tops out
uniform float wet = 0.0;  // rain sheen

varying vec3 v_world;
varying float v_h;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float n = sk_noise(VERTEX * 2.7 + root * 0.37);
	VERTEX += NORMAL * (n - 0.45) * fluff * 2.0;
	v_h = clamp((VERTEX.y - root_y) / max(top_y - root_y, 0.01), 0.0, 1.0);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float above = max(VERTEX.y - root_y, 0.0);
	VERTEX.xz += sk_wind(root, TIME, sway) * above;
	v_world = world;
}

void fragment() {
	float n = sk_fbm(v_world * 1.7);
	vec3 col = mix(base_color, top_color, smoothstep(0.05, 1.0, v_h + (n - 0.5) * 0.35));
	col *= 0.8 + 0.4 * n;
	float speck = step(1.0 - bloom_amount, sk_noise(v_world * 9.0)) * smoothstep(0.25, 0.7, v_h);
	col = mix(col, bloom_color, speck);
	ALBEDO = col;
	ROUGHNESS = mix(0.82, 0.25, wet);
	SPECULAR = 0.25 + wet * 0.3;
	BACKLIGHT = col * 0.55;
	AO = mix(0.55, 1.0, v_h);
	AO_LIGHT_AFFECT = 0.6;
	EMISSION = bloom_color * speck * bloom_glow;
}
