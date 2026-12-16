#include "res://assets/shaders/environment/crest_cascade.gdshaderinc"
uniform sampler2DArray crest_displacement : filter_linear, repeat_disable;
uniform float water_level;
#include "res://assets/shaders/environment/crest_waterline.gdshaderinc"


float slime_surface(vec2 xz) {
	vec3 lod = cascade(xz);
	vec2 rest = xz - sample_lod(crest_displacement, xz, lod).xz;
	return water_level + sample_lod(crest_displacement, rest, lod).y;
}

// Isolated air attachment camera, shared with OpticalLayers.AIR_MASK.
bool air_capture(uint layers) {
	return (layers & 1048575u) == 524289u;
}

// Use the same per-pixel near plane as the ocean, even in a split view.
bool submerged_view(vec2 uv, mat4 inv_projection, mat4 inv_view) {
	return crest_submerged(inv_projection * vec4(uv * 2.0 - 1.0, 1.0, 1.0), inv_view);
}
