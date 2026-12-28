// SLIME_BACKBUFFER_BEGIN
	// Resolve the same MSAA samples straight into the screen-reading
	// shaders' snapshot. The transparent pass still has its own color
	// and depth attachments, and the post-transparent resolve is intact.
	static const String slime_copy = OS::get_singleton()->get_environment("SLIME_OPAQUE_RESOLVE");
	const bool slime_direct = use_msaa && !is_reflection_probe && rb_data.is_valid() &&
			rb->get_view_count() == 1 && rb->get_internal_size() == rb->get_target_size() &&
			!using_separate_specular && !using_upscaling && _render_buffers_can_be_storage() &&
			!_has_compositor_effect(RSE::COMPOSITOR_EFFECT_CALLBACK_TYPE_POST_SKY, p_render_data) &&
			slime_copy != "0";
	const bool slime_color = slime_direct && scene_state.used_screen_texture && !ce_pre_transparent_resolved_color;
	const bool slime_depth = slime_direct && scene_state.used_depth_texture && !ce_pre_transparent_resolved_depth;
	if (slime_color) {
		RENDER_TIMESTAMP("Resolve Direct Screen");
		_render_buffers_ensure_screen_texture(p_render_data);
		RID dst = rb->get_texture_slice(RB_SCOPE_BUFFERS, RB_TEX_BLUR_0, 0, 0);
		RD::get_singleton()->texture_resolve_multisample(rb->get_color_msaa(0), dst);
		const int levels = rb->get_texture_format(RB_SCOPE_BUFFERS, RB_TEX_BLUR_0).mipmaps;
		for (int level = 1; level < levels; ++level) {
			const RID src = dst;
			dst = rb->get_texture_slice(RB_SCOPE_BUFFERS, RB_TEX_BLUR_0, 0, level);
			copy_effects->make_mipmap(src, dst, rb->get_texture_slice_size(RB_SCOPE_BUFFERS, RB_TEX_BLUR_0, level));
		}
	}
	if (slime_depth) {
		RENDER_TIMESTAMP("Resolve Direct Depth");
		_render_buffers_ensure_depth_texture(p_render_data);
		RID dst = rb->get_texture_slice(RB_SCOPE_BUFFERS, RB_TEX_BACK_DEPTH, 0, 0);
		resolve_effects->resolve_depth(rb->get_depth_msaa(0), dst, rb->get_internal_size(), texture_multisamples[msaa]);
	}
#ifdef DEBUG_ENABLED
	if (slime_copy == "trace" && use_msaa && (scene_state.used_screen_texture || scene_state.used_depth_texture)) {
		static unsigned seen = 0;
		const unsigned mask = 1u << (int(slime_color) + 2 * int(slime_depth));
		if ((seen & mask) == 0) {
			seen |= mask;
			print_line(vformat("DIRECT_MSAA color=%d depth=%d needs_color=%d needs_depth=%d size=%s", int(slime_color),
					int(slime_depth), int(ce_pre_transparent_resolved_color), int(ce_pre_transparent_resolved_depth), rb->get_internal_size()));
		}
	}
#endif
	// SLIME_BACKBUFFER_END
