#include "res://assets/shaders/environment/weather_wind.gdshaderinc"

// Only the struck instance bends, with its roots pinned to the terrain.
uniform vec4 tree_strike = vec4(0.0);

vec3 trunk_recoil(mat4 model, vec3 vertex) {
	vec2 delta = model[3].xz - tree_strike.xy;
	if (dot(delta, delta) > 0.0025) { return vec3(0.0); }
	float weight = smoothstep(0.28, 3.8, vertex.y * length(model[1].xyz));
	return transpose(mat3(model)) * vec3(tree_strike.z, 0.0, tree_strike.w) * weight / dot(model[0].xyz, model[0].xyz);
}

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
