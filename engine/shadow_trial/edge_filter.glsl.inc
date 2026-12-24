// In partial coverage, interleave two further eight-tap disks. The
// three copies cover the middle and outer thirds of each area stratum.
// Keep ordinary comparison filtering at contact and on uniform regions.
if (adaptive && s > 0.001 && s < 7.999) {
	const mat2 turn = mat2(-0.5, 0.8660254, -0.8660254, -0.5);
	for (uint j = 0u; j < 8u; ++j) {
		vec2 v = disk_rotation * scene_data_block.data.directional_penumbra_shadow_kernel[j].xy;
		float delta = 1.0 / (3.0 * (float(j)+0.5));
		vec2 low_uv = pssm_coord.xy + (turn * v) * sqrt(1.0 - delta) * tex_scale;
		vec2 high_uv = pssm_coord.xy + (transpose(turn) * v) * sqrt(1.0 + delta) * tex_scale;
		s += textureProj(sampler2DShadow(shadow, shadow_sampler), vec4(low_uv, pssm_coord.z, 1.0));
		s += textureProj(sampler2DShadow(shadow, shadow_sampler), vec4(high_uv, pssm_coord.z, 1.0));
	}
	return half(s / 24.0);
}
