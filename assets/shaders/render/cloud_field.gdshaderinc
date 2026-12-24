// Metres in the island frame. Project the same bank along a view or light ray.
const float CLOUD_BASE = 82.0;
const float CLOUD_DEPTH = 16.0;
const float CLOUD_SCALE = 0.032;

float cloud_hash(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float cloud_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t*t*(3.0 - 2.0*t);
	return mix(mix(cloud_hash(cell), cloud_hash(cell + vec2(1, 0)), t.x),
			mix(cloud_hash(cell + vec2(0, 1)), cloud_hash(cell + vec2(1, 1)), t.x), t.y);
}

float cloud_bank(vec2 p, float coverage) {
	float noise = 0.66 * cloud_noise(p) + 0.34 * cloud_noise(p * 2.19 + vec2(5.8, 3.2));
	return noise - (0.75 - 0.55 * coverage);
}

float cloud_erosion(vec2 footprint, out vec2 curl) {
	curl = vec2(cloud_noise(footprint * 3.3), cloud_noise(footprint * 3.3 + 9.0)) - 0.5;
	vec2 edge = footprint + curl * 0.17;
	return 0.21 * (cloud_noise(edge * 4.6) - 0.5)
		+ 0.105 * (cloud_noise(edge * 11.2) - 0.5)
		+ 0.045 * (cloud_noise(edge * 24.6) - 0.5);
}
