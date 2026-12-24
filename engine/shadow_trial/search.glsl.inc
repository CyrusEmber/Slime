// A narrower inner distribution preserves contact blockers. Test depth
// without interpolating across silhouettes. In reverse Z, larger means nearer.
vec2 disk = scene_data_block.data.directional_penumbra_shadow_kernel[i].xy;
float radius = length(disk);
if (improved) {
	disk *= radius;
}
vec2 suv = pssm_coord.xy + (disk_rotation * disk) * tex_scale;
float d;
if (improved) {
	d = textureLod(sampler2D(shadow, SAMPLER_NEAREST_CLAMP), suv, 0.0).r;
} else {
	d = textureLod(sampler2D(shadow, SAMPLER_LINEAR_CLAMP), suv, 0.0).r;
}
float bias_z = improved ? min(0.001, 0.015 * (1.0 - pssm_coord.z)) * radius * radius : 0.0;
if (d > pssm_coord.z + bias_z) {
	blocker_average += d;
	blocker_count += 1.0;
}
