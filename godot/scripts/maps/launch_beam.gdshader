shader_type spatial;
// Soft updraft column over a launch pad: fades with height, with bands rising up it.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.37, 0.94, 1.0, 1.0);
uniform float energy = 0.6;
uniform float pulse = 0.0;

void fragment() {
	float h = 1.0 - UV.y;  // 0 at the bottom of the cylinder, 1 at the top
	float fade = pow(1.0 - h, 2.2);
	float bands = 0.55 + 0.45 * smoothstep(0.4, 1.0, sin((h * 5.0 - TIME * 2.2) * 6.2831));
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.5);  // brighter at the silhouette
	ALBEDO = color.rgb * energy * fade * bands * (0.35 + edge) * (1.0 + pulse * 3.0);
}
