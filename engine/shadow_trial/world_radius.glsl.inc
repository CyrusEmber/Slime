// Keep the stock signed search offsets. A directional cascade is orthographic
// with near = 0 and reversed depth. Only the final filter footprint changes.
float gap = max(blocker_average - pssm_coord.z, 0.0);
if (mode == 1.0 || mode == 9.0 || mode == -2.0 || mode == 3.0) {
	float distance_world = gap * split_depth;
	// Godot supplies tan(angular diameter), not the angle in radians.
	float slope = tan_diameter;
	if (mode != 3.0) {
		slope /= 1.0 + sqrt(1.0 + slope * slope);
	}
	float radius_world = distance_world * slope * blur;
	// Stock range_pos - range_begin is negative. Match disk orientation.
	tex_scale = -atlas_per_unit * radius_world;
} else if (mode == 2.0) {
	tex_scale *= clamp(gap / max(1.0 - pssm_coord.z, 0.00001), 0.0, 1.0);
} else {
	tex_scale *= gap / (1.0 - blocker_average);
}
