shader_type sky;

float cloud_hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float cloud_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 uv = fract(p);
	uv = uv * uv * (3.0 - 2.0 * uv);
	return mix(mix(cloud_hash(cell), cloud_hash(cell + vec2(1, 0)), uv.x),
		mix(cloud_hash(cell + vec2(0, 1)), cloud_hash(cell + vec2(1)), uv.x), uv.y);
}

void sky() {
	vec3 d = EYEDIR;
	vec3 air = mix(vec3(0.47, 0.75, 0.90), vec3(0.038, 0.23, 0.59), pow(max(d.y, 0.0), 0.37));
	vec2 p = d.xz / max(0.10, d.y + 0.09) * 1.65;
	float clouds = cloud_noise(p) * 0.55 + cloud_noise(p * 2.1) * 0.26
		+ cloud_noise(p * 4.3) * 0.13 + cloud_noise(p * 9.1) * 0.06;
	float cover = smoothstep(0.48, 0.68, clouds) * smoothstep(0.02, 0.18, d.y);
	vec3 cloud_light = mix(vec3(0.85, 0.98, 1.07), vec3(2.8, 2.65, 2.35), smoothstep(0.51, 0.68, clouds));
	COLOR = mix(air, cloud_light, cover);
	if (LIGHT0_ENABLED) {
		float sun = max(0.0, dot(d, LIGHT0_DIRECTION));
		COLOR += vec3(1.0, 0.87, 0.61) * (0.28 * pow(sun, 32.0) + 9.0 * smoothstep(0.9993, 0.9999, sun));
	}
}
