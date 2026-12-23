void RenderForwardClustered::RenderBufferDataForwardClustered::free_sun_masks() {
	for (RID &mask : sun_masks) {
		if (mask.is_valid()) {
			RD::get_singleton()->free_rid(mask);
			mask = RID();
		}
	}
	sun_generation = 0;
	sun_frame = UINT64_MAX;
}

void RenderForwardClustered::RenderBufferDataForwardClustered::prepare_sun_masks(uint64_t p_generation, Size2i p_size) {
	if (p_generation == 0 || sun_size != p_size) {
		free_sun_masks();
		if (p_generation == 0) {
			return;
		}
	}
	const uint64_t frame = RSG::rasterizer->get_frame_number();
	if (sun_frame == frame && sun_generation == p_generation) {
		return;
	}
	RD *device = RD::get_singleton();
	const uint32_t bytes = p_size.x * p_size.y * sizeof(uint32_t);
	if (!sun_masks[0].is_valid()) {
		for (RID &mask : sun_masks) {
			mask = device->storage_buffer_create(bytes);
			if (!mask.is_valid()) {
				free_sun_masks();
				return;
			}
		}
		sun_size = p_size;
	}
	if (sun_frame + 1 != frame || sun_generation != p_generation) {
		device->buffer_clear(sun_masks[(frame & 1) ^ 1], 0, bytes);
	}
	device->buffer_clear(sun_masks[frame & 1], 0, bytes);
	sun_frame = frame;
	sun_generation = p_generation;
}
