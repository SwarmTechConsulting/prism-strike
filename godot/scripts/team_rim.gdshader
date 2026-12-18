shader_type spatial;
// Team rim: a thin additive fresnel glow in the team colour, laid over each hero
// model (material_overlay), so teams read against the pale arenas and through
// ability effects without changing each hero's own suit colour.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 team_color : source_color = vec4(0.31, 0.55, 1.0, 1.0);
uniform float power = 2.6;
uniform float strength = 1.1;

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), power);
	ALBEDO = team_color.rgb * f * strength;
}
