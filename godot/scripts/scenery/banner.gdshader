shader_type spatial;
// Hanging cloth banner: ripples in the wind from the hem upwards (pinned at the
// top), team colour with a prism emblem and a glowing hem.
render_mode cull_disabled;

#include "res://scripts/scenery/noise.gdshaderinc"

uniform vec3 color : source_color = vec3(0.31, 0.55, 1.0);
uniform vec3 trim : source_color = vec3(0.9, 0.95, 1.0);
uniform float glow = 2.0;
uniform float flutter = 0.35;

void vertex() {
	float free = UV.y;  // 0 at the pinned top, 1 at the hem
	vec3 root = MODEL_MATRIX[3].xyz;
	float t = TIME * 2.2 + root.x * 0.3 + root.z * 0.2;
	float wave = sin(t + UV.y * 5.0 + UV.x * 2.0) * 0.6 + sin(t * 1.7 + UV.y * 9.0) * 0.25;
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + root.x * 0.02 + root.z * 0.015);
	VERTEX.z += wave * flutter * free * gust;
	VERTEX.x += sin(t * 0.7 + UV.y * 3.0) * flutter * 0.25 * free;
}

float tri(vec2 p, float r) {
	// signed distance to an upward equilateral triangle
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
	vec2 uv = UV;
	float n = sk_noise(vec3(uv * vec2(40.0, 80.0), 0.0));
	vec3 col = color * (0.82 + 0.12 * n);
	// emblem
	vec2 p = (uv - vec2(0.5, 0.36)) * vec2(1.0, 2.2);
	float d = tri(vec2(p.x, -p.y), 0.26);
	float ring = 1.0 - smoothstep(0.0, 0.025, abs(d));
	float inner = 1.0 - smoothstep(-0.01, 0.0, d + 0.09);
	col = mix(col, trim, max(ring, inner * 0.85));
	// side stripes and hem
	float stripe = step(abs(uv.x - 0.5), 0.47) * (1.0 - step(abs(uv.x - 0.5), 0.43));
	float hem = smoothstep(0.9, 0.93, uv.y);
	col = mix(col, trim, stripe * 0.9);
	ALBEDO = col;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	BACKLIGHT = col * 0.4;
	EMISSION = trim * (hem + ring * 0.6) * glow + color * 0.15;
}
