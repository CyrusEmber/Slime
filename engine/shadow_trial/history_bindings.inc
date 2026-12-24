// Called before each Forward+ pass. Opaque and gel draws share the same
// current target. Only one clear is allowed per viewport and rendered frame.
RID prior = scene_shader.default_vec4_xform_buffer;
RID next = prior;
const int mode = OS::get_singleton()->get_environment("SLIME_SUN_TRIAL").to_int();
if (mode >= 2 && rb_data.is_valid() && !is_multiview && p_use_directional_shadow_atlas) {
	const uint64_t frame = RSG::rasterizer->get_frame_number();
	const Size2i size = rb->get_internal_size();
	const uint32_t bytes = size.x * size.y * sizeof(uint32_t);
	RD *device = RD::get_singleton();
	if (!rb_data->sun_masks[0].is_valid()) {
		for (RID &mask : rb_data->sun_masks) {
			mask = device->storage_buffer_create(bytes);
		}
	}
	next = rb_data->sun_masks[frame & 1];
	prior = rb_data->sun_masks[(frame & 1) ^ 1];
	if (rb_data->sun_frame != frame || rb_data->sun_mode != mode) {
		if (rb_data->sun_frame + 1 != frame || rb_data->sun_mode != mode) {
			device->buffer_clear(prior, 0, bytes);
		}
		device->buffer_clear(next, 0, bytes);
		rb_data->sun_frame = frame;
		rb_data->sun_mode = mode;
	}
}
for (int idx = 0; idx < 2; idx++) {
	RD::Uniform history;
	history.uniform_type = RD::UNIFORM_TYPE_STORAGE_BUFFER;
	history.binding = 37 + idx;
	history.append_id(idx == 0 ? prior : next);
	uniforms.push_back(history);
}
