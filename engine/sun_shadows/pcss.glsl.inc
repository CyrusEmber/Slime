#ifndef SHADOWS_DISABLED
half sample_sun_shadow(texture2D shadow, vec3 coord, vec2 search_scale,
		vec2 atlas_per_unit, float split_depth, float tan_diameter, float blur, uint phase) {
	uint count = sc_directional_penumbra_shadow_samples();
	float frame = phase != 0u ? float(phase - 1u) : scene_data_block.data.taa_frame_count;
	float angle = quick_hash(gl_FragCoord.xy + vec2(frame * 5.588238)) * 2.0 * M_PI;
	float c = cos(angle);
	float s = sin(angle);
	mat2 rotation = mat2(c, -s, s, c);

	// Convert tan(angular diameter) to tan(angular radius) in both footprints.
	float divisor = 1.0 + sqrt(1.0 + tan_diameter * tan_diameter);
	vec2 search_uv = search_scale / divisor;
	float center = textureLod(sampler2D(shadow, SAMPLER_NEAREST_CLAMP), coord.xy, 0.0).r;
	float blockers = center > coord.z ? 1.0 : 0.0;
	float depth_sum = center * blockers;
	SPEC_CONSTANT_LOOP_ANNOTATION
	for (uint j = 0u; j < count; ++j) {
		vec2 v = scene_data_block.data.directional_penumbra_shadow_kernel[j].xy;
		vec2 uv = coord.xy + search_uv * (rotation * (v * length(v)));
		float z = textureLod(sampler2D(shadow, SAMPLER_NEAREST_CLAMP), uv, 0.0).r;
		if (z > coord.z) {
			depth_sum += z;
			blockers += 1.0;
		}
	}
	if (blockers == 0.0) {
		return half(1.0);
	}

	// Reversed orthographic depth is linear within a cascade.
	float gap = max(depth_sum / blockers - coord.z, 0.0) * split_depth;
	vec2 radius = -atlas_per_unit * (gap * (tan_diameter / divisor) * blur);
	float visibility = 0.0;
	SPEC_CONSTANT_LOOP_ANNOTATION
	for (uint j = 0u; j < count; ++j) {
		vec2 v = rotation * scene_data_block.data.directional_penumbra_shadow_kernel[j].xy;
		visibility += textureProj(sampler2DShadow(shadow, shadow_sampler), vec4(coord.xy + v * radius, coord.z, 1.0));
	}
	// Only mixed coverage needs the inner and outer thirds of each area stratum.
	if (visibility > 0.001 && visibility < float(count) - 0.001) {
		const mat2 turn = mat2(-0.5, 0.8660254, -0.8660254, -0.5);
		for (uint j = 0u; j < count; ++j) {
			vec2 v = rotation * scene_data_block.data.directional_penumbra_shadow_kernel[j].xy;
			float delta = 1.0 / (3.0 * (float(j) + 0.5));
			vec2 lo = coord.xy + (turn * v) * sqrt(1.0 - delta) * radius;
			vec2 hi = coord.xy + (transpose(turn) * v) * sqrt(1.0 + delta) * radius;
			visibility += textureProj(sampler2DShadow(shadow, shadow_sampler), vec4(lo, coord.z, 1.0));
			visibility += textureProj(sampler2DShadow(shadow, shadow_sampler), vec4(hi, coord.z, 1.0));
		}
		return half(visibility / (3.0 * float(count)));
	}
	return half(visibility / float(count));
}
#endif
