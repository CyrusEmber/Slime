#include "res://assets/shaders/environment/weather_wind.gdshaderinc"

float bark_weight(float height) {
	return 0.43 * smoothstep(0.0, 2.1, height);
}

float foliage_weight(float height, float radius, float is_grass) {
	float grass = 0.13 * smoothstep(0.0, 0.31, height);
	float frond = 0.065 + 0.19 * smoothstep(0.0, 1.2, radius);
	return mix(frond, grass, is_grass);
}

float crown_rim(float burn_back, float reach, float u) {
	return 1.55 * (1.0 - burn_back) - reach - 0.12 * max(0.0, u);
}
