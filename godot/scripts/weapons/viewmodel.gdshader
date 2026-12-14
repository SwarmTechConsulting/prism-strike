shader_type spatial;
// First-person weapon and arms. Drawn with its own field of view, so the gun looks
// the same at any FOV setting, and pulled toward the near plane in depth, so it
// never clips into walls. Godot uses reversed Z: clip z == w is the near plane.
render_mode cull_back, depth_draw_opaque, shadows_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.5;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform float clearcoat_amount : hint_range(0.0, 1.0) = 0.0;
uniform float rim_amount : hint_range(0.0, 1.0) = 0.0;
// Fine detail normal map, projected in object space (the parts have no UVs).
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float detail_strength = 0.0;
uniform float detail_scale = 10.0;
uniform float vm_fov = 58.0;

varying vec3 obj_pos;
varying vec3 obj_nrm;

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float f = 1.0 / tan(radians(vm_fov) * 0.5);
	POSITION.xy *= f / abs(PROJECTION_MATRIX[1][1]);
	POSITION.z = mix(POSITION.z, POSITION.w, 0.9);
}

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = emission.rgb * emission_energy;
	CLEARCOAT = clearcoat_amount;
	CLEARCOAT_ROUGHNESS = 0.15;
	RIM = rim_amount;
	RIM_TINT = 0.4;
	if (detail_strength > 0.0) {
		vec3 w = pow(abs(normalize(obj_nrm)), vec3(4.0));
		w /= (w.x + w.y + w.z);
		vec3 p = obj_pos * detail_scale;
		vec3 n = texture(detail_normal, p.zy).rgb * w.x + texture(detail_normal, p.xz).rgb * w.y + texture(detail_normal, p.xy).rgb * w.z;
		NORMAL_MAP = n;
		NORMAL_MAP_DEPTH = detail_strength;
	}
}
