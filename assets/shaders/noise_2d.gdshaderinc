// Preserve each material's lattice when sharing the interpolation code.
const vec3 ISLET_HASH_SCALE = vec3(0.1031);
const vec3 DETAIL_HASH_SCALE = vec3(0.1031, 0.1030, 0.0973);

float hash_2d(vec2 cell, vec3 scale) {
	vec3 p = fract(cell.xyx * scale);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec2 p, vec3 scale) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 t = f * f * (3.0 - 2.0 * f);
	float a = mix(hash_2d(cell, scale), hash_2d(cell + vec2(1, 0), scale), t.x);
	float b = mix(hash_2d(cell + vec2(0, 1), scale), hash_2d(cell + vec2(1, 1), scale), t.x);
	return mix(a, b, t.y);
}
