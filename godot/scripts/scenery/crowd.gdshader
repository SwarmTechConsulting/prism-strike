shader_type spatial;
// Arena crowd (MultiMesh of blocks): each fan bobs on their own beat, jumps now
// and then, and some hold up phone lights that twinkle.
render_mode cull_back;

uniform vec3 color : source_color = vec3(0.31, 0.55, 1.0);
uniform float energy = 1.6;
uniform float hype = 1.0;

varying float v_phone;
varying float v_y;

float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void vertex() {
	v_y = VERTEX.y + 0.5;  // 0 at the feet, 1 at the head (unit box)
	float id = float(INSTANCE_ID);
	float phase = h1(id) * 6.2831;
	float speed = 2.0 + h1(id + 3.1) * 1.5;
	float bob = max(0.0, sin(TIME * speed + phase)) * 0.12 * hype;
	float jump = pow(max(0.0, sin(TIME * 0.9 + h1(id + 7.0) * 40.0)), 24.0) * 0.5 * hype;
	VERTEX.y += bob + jump;
	v_phone = step(0.9, h1(id + 11.0)) * (0.6 + 0.4 * sin(TIME * 3.0 + phase * 3.0));
}

void fragment() {
	ALBEDO = color * 0.4;
	ROUGHNESS = 0.8;
	EMISSION = color * energy * (0.7 + 0.3 * v_y) + vec3(1.0, 0.95, 0.85) * v_phone * 3.0 * step(0.85, v_y);
}
