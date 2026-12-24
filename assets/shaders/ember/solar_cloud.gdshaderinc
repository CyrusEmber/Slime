#include "res://assets/shaders/render/cloud_field.gdshaderinc"
global uniform vec4 island_clouds;

// Reconstruct the same moving column as the sky at three optical depths.
// The sun meshes render in front of the sky pass, so its alpha isn't available.
float solar_cloud(vec3 eye, vec3 ray) {
	if (ray.y < 0.055 || eye.y >= CLOUD_BASE + CLOUD_DEPTH) { return 0.0; }
	float low = max(eye.y, CLOUD_BASE);
	float span = CLOUD_BASE + CLOUD_DEPTH - low;
	vec2 middle = (eye.xz + ray.xz * ((low + 0.45 * span - eye.y) / ray.y)) * CLOUD_SCALE - island_clouds.xy;
	vec2 curl;
	float erosion = cloud_erosion(middle, curl);
	middle += curl * 0.14;
	float column = 0.0;
	for (int i = 0; i < 3; i++) {
		float f = (float(i) + 0.5) / 3.0;
		float z = (low + span * f - CLOUD_BASE) / CLOUD_DEPTH;
		vec2 at = middle + ray.xz * (span * (f - 0.45) * 0.70 * CLOUD_SCALE);
		float density = cloud_bank(at, island_clouds.z) + erosion - 0.65 * (z - 0.4) * (z - 0.4);
		column += max(0.0, density);
	}
	return (1.0 - exp(-column * 0.55 * span / ray.y)) * smoothstep(0.055, 0.24, ray.y);
}
