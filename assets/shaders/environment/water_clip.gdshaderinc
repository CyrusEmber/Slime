// Only the mirror camera uses layer 2 alone. Main cameras also see layer 1.
// Surface height and the sign of the side facing the original camera.
uniform vec2 shore_mirror_plane = vec2(0.0, 1.0);

bool outside_shore_mirror(uint camera_layers, float world_y) {
	return camera_layers == 2u && (world_y - shore_mirror_plane.x) * shore_mirror_plane.y < 0.0;
}
