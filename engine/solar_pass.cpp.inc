	// SLIME_SOLAR_BEGIN
	// Blend the solar corona into the original HDR scene before resolve.
	// The opaque sun and frame have already populated depth.
	int solar_count = 0;
	if (rb_data.is_valid() && !is_reflection_probe && scene_state.used_screen_texture) {
		auto &alpha = render_list[RENDER_LIST_ALPHA];
		const uint32_t reads = GeometryInstanceSurfaceDataCache::FLAG_USES_SCREEN_TEXTURE | GeometryInstanceSurfaceDataCache::FLAG_USES_DEPTH_TEXTURE;
		while (solar_count < int(alpha.elements.size()) && alpha.elements[solar_count]->sort.priority == 0 &&
				!(alpha.elements[solar_count]->flags & reads)) {
			solar_count++;
		}
		if (solar_count) {
			RENDER_TIMESTAMP("Solar corona");
			const uint32_t flags = (color_pass_flags | uint32_t(COLOR_PASS_FLAG_TRANSPARENT)) &
					~uint32_t(COLOR_PASS_FLAG_SEPARATE_SPECULAR | COLOR_PASS_FLAG_MOTION_VECTORS);
			RID uniforms = _setup_render_pass_uniform_set(RENDER_LIST_ALPHA, p_render_data, radiance_texture, samplers, opaque_pass_uniform_buffer_index, true);
			RenderListParameters solar(alpha.elements.ptr(), alpha.element_info.ptr(), solar_count, reverse_cull, PASS_MODE_COLOR,
					flags, false, p_render_data->directional_light_soft_shadows, uniforms,
					get_debug_draw_mode() == RSE::VIEWPORT_DEBUG_DRAW_WIREFRAME, Vector2(), p_render_data->scene_data->lod_distance_multiplier,
					p_render_data->scene_data->screen_mesh_lod_threshold, p_render_data->scene_data->view_count, 0, base_specialization);
			_render_list_with_draw_list(&solar, rb_data->get_color_pass_fb(flags), RD::DRAW_DEFAULT_ALL, Vector<Color>(), 0.0f, 0u, p_render_data->render_region);
		}
	}
	// SLIME_SOLAR_END
