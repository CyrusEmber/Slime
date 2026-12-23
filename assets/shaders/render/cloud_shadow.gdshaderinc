#include "res://assets/shaders/render/cloud_field.gdshaderinc"
global uniform vec4 island_clouds;
global uniform vec3 island_sun;

float cloud_transmission(vec3 world) {
	if (island_clouds.w <= 0.0) { return 1.0; }
	float distance_up = max(CLOUD_BASE + 0.45 * CLOUD_DEPTH - world.y, 0.0);
	vec2 p = world.xz + island_sun.xz * (distance_up / max(island_sun.y, 0.08));
	float depth = cloud_bank(p * CLOUD_SCALE - island_clouds.xy, island_clouds.z);
	return 1.0 - island_clouds.w * smoothstep(-0.055, 0.18, depth);
}
