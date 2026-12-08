shader_type spatial;
varying vec3 terrain_position;

float stone_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t *= t * (3.0 - 2.0 * t);
	vec4 sites = dot(cell, vec2(127.1, 311.7)) + vec4(0.0, 127.1, 311.7, 438.8);
	vec4 values = fract(sin(sites) * 4375.54);
	return mix(mix(values.x, values.y, t.x), mix(values.z, values.w, t.x), t.y);
}

void vertex() {
	terrain_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = terrain_position.xz;
	float coarse = stone_noise(p * 3.2);
	float striation = stone_noise(p * vec2(11.0, 23.0) + coarse * 2.0);
	float grit = stone_noise(p * 84.0);
	float damp = 1.0 - smoothstep(-0.26, 0.09, terrain_position.y);
	float flecks = smoothstep(0.75, 0.96, grit) * striation;
	ALBEDO = COLOR.rgb * (0.66 + 0.39 * coarse + 0.35 * striation + 0.16 * grit + 0.45 * flecks);
	ALBEDO *= 1.0 - 0.32 * damp;
	ROUGHNESS = mix(0.84, 0.29, damp);
}
