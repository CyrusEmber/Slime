// Only the mirror camera uses layer 2 alone. Main cameras also see layer 1.
uniform float water_clip_y = 0.0;

bool below_mirror_plane(uint camera_layers, float world_y) {
	return camera_layers == 2u && world_y < water_clip_y;
}
