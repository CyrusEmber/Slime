		// SLIME_GEL_BEGIN
		// Skip the corona while preserving instance indices for later draws.
		if (solar_count) {
			render_list_params.elements += solar_count;
			render_list_params.element_info += solar_count;
			render_list_params.element_offset += solar_count;
			render_list_params.element_count -= solar_count;
		}
		int gel_count = 0;
		if (rb_data.is_valid() && !is_reflection_probe && scene_state.used_screen_texture && scene_state.used_depth_texture) {
			const uint32_t inputs = GeometryInstanceSurfaceDataCache::FLAG_USES_SCREEN_TEXTURE | GeometryInstanceSurfaceDataCache::FLAG_USES_DEPTH_TEXTURE;
			while (gel_count < render_list_params.element_count && render_list_params.elements[gel_count]->sort.priority == 1 &&
					(render_list_params.elements[gel_count]->flags & inputs) == inputs) {
				gel_count++;
			}
		}
		if (gel_count) {
			RENDER_TIMESTAMP("Reflective gel");
			RenderListParameters gel = render_list_params;
			gel.element_count = gel_count;
			_render_list_with_draw_list(&gel, alpha_framebuffer, RD::DRAW_DEFAULT_ALL, Vector<Color>(), 0.0f, 0u, p_render_data->render_region);
			render_list_params.elements += gel_count;
			render_list_params.element_info += gel_count;
			render_list_params.element_offset += gel_count;
			render_list_params.element_count -= gel_count;

			const Size2i size = rb->get_internal_size();
			const Rect2i screen(Point2i(), size);
			static const String mode = OS::get_singleton()->get_environment("SLIME_GEL_COPY");
			static const bool compare = mode == "compare";
			static const bool force_full = mode == "full";
			static unsigned sample = 0;
			// ABBA cancels linear drift and samples both parities of the renderer.
			bool full = force_full || (compare && ((0x9u >> (sample++ % 4)) & 1)) || rb->get_view_count() != 1 || !_render_buffers_can_be_storage();
			Rect2i region;
			const Transform3D view = p_render_data->scene_data->cam_transform.affine_inverse();
			const Projection &projection = p_render_data->scene_data->cam_projection;
			for (int i = 0; i < gel_count && !full; i++) {
				const AABB &bounds = gel.elements[i]->owner->transformed_aabb;
				for (int j = 0; j < 8; j++) {
					Vector3 point = view.xform(bounds.get_endpoint(j));
					if (-point.z <= projection.get_z_near()) {
						full = true;
						break;
					}
					Vector3 ndc = projection.xform(point);
					Point2i pixel(int((1 + CLAMP(ndc.x, -1, 1)) * size.x * 0.5), int((1 - CLAMP(ndc.y, -1, 1)) * size.y * 0.5));
					if (i == 0 && j == 0) {
						region = Rect2i(pixel, Size2i(1, 1));
					}
					region.expand_to(pixel);
				}
			}
			region = region.grow(3).intersection(screen);
			if (compare) {
				RD::get_singleton()->capture_timestamp("Gel/Begin");
			}
			if (use_msaa) {
				for (uint32_t v = 0; v < rb->get_view_count(); v++) {
					RD::get_singleton()->texture_resolve_multisample(rb->get_color_msaa(v), rb->get_internal_texture(v));
					resolve_effects->resolve_depth(rb->get_depth_msaa(v), rb->get_depth_texture(v), size, texture_multisamples[msaa]);
				}
			}
			full = full || region == screen || !region.has_area();
			if (compare) {
				RD::get_singleton()->capture_timestamp(full ? "Gel/Full" : "Gel/Local");
			}
			if (full) {
				_render_buffers_copy_screen_texture(p_render_data);
				_render_buffers_copy_depth_texture(p_render_data);
			} else {
				const StringName name = !rb->has_upscaled_texture() || size == rb->get_target_size() ? RB_TEX_BLUR_0 : RB_TEX_BACK_COLOR;
				RID dest = rb->get_texture_slice(RB_SCOPE_BUFFERS, name, 0, 0);
				copy_effects->copy_to_rect(rb->get_internal_texture(0), dest, region);
				copy_effects->copy_to_rect(rb->get_depth_texture(0), rb->get_texture_slice(RB_SCOPE_BUFFERS, RB_TEX_BACK_DEPTH, 0, 0), region);
				const int levels = rb->get_texture_format(RB_SCOPE_BUFFERS, name).mipmaps;
				for (int mip = 1; mip < levels; mip++) {
					RID source = dest;
					dest = rb->get_texture_slice(RB_SCOPE_BUFFERS, name, 0, mip);
					const Size2i extent = rb->get_texture_slice_size(RB_SCOPE_BUFFERS, name, mip);
					const Point2i start = region.position / 2;
					const Point2i end = (region.get_end() + Point2i(1, 1)) / 2;
					region = Rect2i(start, end - start).intersection(Rect2i(Point2i(), extent));
					if (!region.has_area()) {
						break;
					}
					copy_effects->make_mipmap(source, dest, region.size, region.position);
				}
			}
			if (compare) {
				RD::get_singleton()->capture_timestamp("Gel/End");
			}
			RENDER_TIMESTAMP("Remaining transparency");
		}
		// SLIME_GEL_END
