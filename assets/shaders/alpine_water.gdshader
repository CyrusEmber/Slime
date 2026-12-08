shader_type spatial;
varying vec2 lake_position;

void vertex() {
	lake_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = lake_position;
	float gust = 0.5 + 0.5 * sin(0.85 * p.x + 0.6 * sin(p.y * 1.7));
	float wave = dot(p, vec2(2.1, 13.7)) + TIME * 1.3 + 2.2 * sin(p.x * 2.2 + p.y);
	float cross_wave = dot(p, vec2(-8.4, 4.2)) - TIME * 0.78 + sin(p.y * 3.2);
	vec2 slope = (vec2(0.014, 0.055) * cos(wave) + vec2(-0.026, 0.014) * cos(cross_wave)) * (0.28 + gust);
	NORMAL_MAP = normalize(vec3(slope, 1.0)) * 0.5 + 0.5;
	float variation = 0.5 + 0.5 * sin(p.x * 0.48 + 1.4 * sin(p.y * 0.55));
	ALBEDO = mix(vec3(0.009, 0.087, 0.12), vec3(0.023, 0.19, 0.17), variation);
	ROUGHNESS = 0.12;
	SPECULAR = 0.72;
}
