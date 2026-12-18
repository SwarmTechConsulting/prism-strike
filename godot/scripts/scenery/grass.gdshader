shader_type spatial;
// Grass blades in planters (MultiMesh): a tapered strip, dark at the root and
// light at the tip, bending in the wind from the root up.
render_mode cull_disabled, depth_draw_opaque;

#include "res://scripts/scenery/noise.gdshaderinc"

uniform vec3 root_color : source_color = vec3(0.08, 0.28, 0.2);
uniform vec3 tip_color : source_color = vec3(0.62, 0.9, 0.55);
uniform float sway = 0.22;

varying float v_t;

void vertex() {
	v_t = UV.y;  // 0 at the root, 1 at the tip
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = v_t * v_t;
	vec2 w = sk_wind(world, TIME, sway);
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * vec3(w.x, 0.0, w.y)) * bend;
	NORMAL = mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.6);
}

void fragment() {
	vec3 col = mix(root_color, tip_color, v_t) * (0.85 + 0.3 * COLOR.r);
	ALBEDO = col;
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
	BACKLIGHT = col * 0.5;
	AO = mix(0.4, 1.0, v_t);
	AO_LIGHT_AFFECT = 0.7;
}
