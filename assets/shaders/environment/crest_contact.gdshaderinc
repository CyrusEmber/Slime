#include "res://addons/crest/shaders/include/crest_ocean_data.gdshaderinc"

// Island geometry is a single plane. Select the same pair of cascades as
// Crest's tiled ocean, including its blend across camera scale changes.
int contact_lod(vec2 p, out float blend) {
	vec2 d = abs(p - ocean_center_pos.xz);
	float distance_tiles = max(d.x, d.y) / ocean_scale;
	int slice = min(int(log2(max(1.0, distance_tiles))), int(slice_count) - 2);
	float alpha = distance_tiles * exp2(-float(slice)) - 1.0;
	blend = clamp((alpha - lod_alpha_black_point_fade) / lod_alpha_black_point_white_point_fade, 0.0, 1.0);
	if (slice == 0) {
		blend = min(1.0, blend + mesh_scale_lerp);
	}
	return slice;
}

vec3 contact_displacement(vec2 xz) {
	float blend;
	int lod = contact_lod(xz, blend);
	return mix(crest_sample_displacements(crest_world_to_safe_uv(xz, lod)).xyz,
			crest_sample_displacements(crest_world_to_safe_uv(xz, lod + 1)).xyz, blend);
}
