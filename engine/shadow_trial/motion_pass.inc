RID recording = scene_shader.default_vec4_xform_buffer;
if (rb_data.is_valid() && p_use_directional_shadow_atlas && rb->get_internal_size() == Size2i(1280,720) &&
		p_render_data && p_render_data->scene_data) {
	const uint32_t mask = p_render_data->scene_data->camera_visible_layers;
	const String folder = OS::get_singleton()->get_environment("SLIME_MOTION_DIR");
	if ((mask & (1u << 26)) && !folder.is_empty()) {
		RD *device = RD::get_singleton();
		const uint32_t bytes = 1024 * 640 * sizeof(uint32_t);
		const int index = OS::get_singleton()->get_environment("SLIME_MOTION_FRAME").to_int();
		if (!rb_data->ray_data.is_valid()) {
			rb_data->ray_data = device->storage_buffer_create(bytes);
		}
		recording = rb_data->ray_data;
		if (rb_data->motion_index != index) {
			if (rb_data->motion_index >= 0) {
				const String prefix = (mask & (1u << 27)) ? "v2-" : "v1-";
				Vector<uint8_t> result = device->buffer_get_data(recording);
				Ref<FileAccess> file = FileAccess::open(folder.path_join(prefix + itos(rb_data->motion_index) + ".bin"), FileAccess::WRITE);
				if (file.is_valid()) {
					file->store_buffer(result);
				}
			}
			device->buffer_clear(recording, 0, bytes);
			rb_data->motion_index = index;
		}
	}
}
RD::Uniform motion_uniform;
motion_uniform.uniform_type = RD::UNIFORM_TYPE_STORAGE_BUFFER;
motion_uniform.binding = 39;
motion_uniform.append_id(recording);
uniforms.push_back(motion_uniform);
