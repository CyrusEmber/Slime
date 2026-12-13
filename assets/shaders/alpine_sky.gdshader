shader_type sky;

#include "res://assets/shaders/noise_2d.gdshaderinc"

void sky() {
	vec3 d = EYEDIR;
	vec3 air = mix(vec3(0.47, 0.75, 0.90), vec3(0.038, 0.23, 0.59), pow(max(d.y, 0.0), 0.37));
	vec2 p = d.xz / max(0.10, d.y + 0.09) * 1.65;
	float clouds = value_noise(p, DETAIL_HASH_SCALE) * 0.55 + value_noise(p * 2.1, DETAIL_HASH_SCALE) * 0.26
		+ value_noise(p * 4.3, DETAIL_HASH_SCALE) * 0.13 + value_noise(p * 9.1, DETAIL_HASH_SCALE) * 0.06;
	float cover = smoothstep(0.48, 0.68, clouds) * smoothstep(0.02, 0.18, d.y);
	vec3 cloud_light = mix(vec3(0.85, 0.98, 1.07), vec3(2.8, 2.65, 2.35), smoothstep(0.51, 0.68, clouds));
	COLOR = mix(air, cloud_light, cover);
	if (LIGHT0_ENABLED) {
		float sun = max(0.0, dot(d, LIGHT0_DIRECTION));
		COLOR += vec3(1.0, 0.87, 0.61) * (0.28 * pow(sun, 32.0) + 9.0 * smoothstep(0.9993, 0.9999, sun));
	}
}
