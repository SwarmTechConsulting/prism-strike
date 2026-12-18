// Small value-noise helpers shared by the scenery shaders.
float sk_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float sk_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(sk_hash(i + vec3(0, 0, 0)), sk_hash(i + vec3(1, 0, 0)), f.x),
				   mix(sk_hash(i + vec3(0, 1, 0)), sk_hash(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(sk_hash(i + vec3(0, 0, 1)), sk_hash(i + vec3(1, 0, 1)), f.x),
				   mix(sk_hash(i + vec3(0, 1, 1)), sk_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float sk_fbm(vec3 p) {
	return sk_noise(p) * 0.55 + sk_noise(p * 2.03) * 0.3 + sk_noise(p * 4.1) * 0.15;
}

// Gentle wind: a slow gust that rolls across the map plus a quicker flutter.
vec2 sk_wind(vec3 world, float time, float strength) {
	float gust = 0.6 + 0.4 * sin(time * 0.35 + world.x * 0.02 + world.z * 0.015);
	float t = time * 1.4 + world.x * 0.18 + world.z * 0.13;
	return vec2(sin(t) + 0.35 * sin(t * 2.3 + 1.7), cos(t * 0.8) * 0.6) * strength * gust;
}
