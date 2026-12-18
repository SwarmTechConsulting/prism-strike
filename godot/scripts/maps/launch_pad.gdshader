shader_type spatial;
// Launch pad face: a bright rim, rings rippling outwards and chevrons running
// towards the launch direction (the mesh's -Z). Additive, so it glows on any floor.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.37, 0.94, 1.0, 1.0);
uniform float energy = 2.5;
uniform float pulse = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;  // -1..1, y = -1 at the launch side
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float rim = smoothstep(0.84, 0.9, r) * (1.0 - smoothstep(0.95, 1.0, r));
	float ripple = pow(max(0.0, sin((r * 3.0 + TIME * 1.6) * 6.2831)), 6.0) * (1.0 - r) * 0.55;
	vec2 q = vec2(abs(p.x), p.y);
	float chev_v = fract(q.y * 1.6 - q.x * 1.4 + TIME * 1.1);
	float chev = smoothstep(0.55, 0.7, chev_v) * (1.0 - smoothstep(0.82, 0.95, chev_v));
	chev *= step(q.x, 0.42) * (1.0 - smoothstep(0.55, 0.7, r));
	float core = (1.0 - smoothstep(0.0, 0.25, r)) * 0.35;
	float glow = rim * 1.4 + ripple + chev * 1.1 + core + 0.06;
	ALBEDO = color.rgb * glow * energy * (1.0 + pulse * 2.5);
}
