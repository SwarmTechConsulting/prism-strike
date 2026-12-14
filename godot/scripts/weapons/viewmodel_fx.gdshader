shader_type spatial;
// Additive glow for first-person muzzle flashes, with the same field of view and
// depth pull as viewmodel.gdshader so it sits on the gun's muzzle.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D tex : source_color, filter_linear;
uniform vec4 color : source_color = vec4(1.0);
uniform float energy = 4.0;
uniform float vm_fov = 58.0;

void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float f = 1.0 / tan(radians(vm_fov) * 0.5);
	POSITION.xy *= f / abs(PROJECTION_MATRIX[1][1]);
	POSITION.z = mix(POSITION.z, POSITION.w, 0.92);
}

void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = color.rgb * energy * t.rgb;
	ALPHA = t.a * color.a;
}
