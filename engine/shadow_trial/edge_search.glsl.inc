// With orthographic directional shadows no blocker can lie farther
// than the near plane. Convert the search cone to B's half-angle too.
if (adaptive) {
	vec2 search_uv = tex_scale / (1.0 + sqrt(1.0 + tan_diameter * tan_diameter));
	float center_z = textureLod(sampler2D(shadow, SAMPLER_NEAREST_CLAMP), pssm_coord.xy, 0.0).r;
	if (center_z > pssm_coord.z) {
		blocker_average = center_z;
		blocker_count = 1.0;
	}
	// Keep the nearest sample on the correct side of depth discontinuities.
	for (uint j = 0u; j < 8u; ++j) {
		vec2 v = scene_data_block.data.directional_penumbra_shadow_kernel[j].xy;
		vec2 uv = pssm_coord.xy + search_uv * (disk_rotation * (v * length(v)));
		float z = textureLod(sampler2D(shadow, SAMPLER_NEAREST_CLAMP), uv, 0.0).r;
		if (z > pssm_coord.z) {
			blocker_average += z;
			blocker_count += 1.0;
		}
	}
}
