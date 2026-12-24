RID ray_binding = scene_shader.default_vec4_xform_buffer;
if (rb_data.is_valid() && p_use_directional_shadow_atlas && rb->get_internal_size() == Size2i(1280, 720)) {
	const String path = OS::get_singleton()->get_environment("SLIME_RT_FILE");
	if (!path.is_empty()) {
		RD *device = RD::get_singleton();
		if (!rb_data->ray_data.is_valid()) {
			Vector<uint8_t> data = FileAccess::get_file_as_bytes(path);
			if (data.size() >= 16 * (2 + 432 + 3)) {
				rb_data->ray_data = device->storage_buffer_create(data.size(), data);
			}
		}
		if (rb_data->ray_data.is_valid()) {
			ray_binding = rb_data->ray_data;
			if (!rb_data->ray_saved && OS::get_singleton()->get_environment("SLIME_SUN_TRIAL") == "6") {
				Vector<uint8_t> result = device->buffer_get_data(ray_binding);
				Ref<FileAccess> file = FileAccess::open(path + ".observed", FileAccess::WRITE);
				if (file.is_valid()) {
					file->store_buffer(result);
					rb_data->ray_saved = true;
				}
			}
		}
	}
}
RD::Uniform ray_uniform;
ray_uniform.uniform_type = RD::UNIFORM_TYPE_STORAGE_BUFFER;
ray_uniform.binding = 37;
ray_uniform.append_id(ray_binding);
uniforms.push_back(ray_uniform);
