// SLIME_LOCAL_BEGIN
		// Only laboratory lamps use the exact 20-layer mask. Leave the
		// default 32-bit mask on the native path, including for A/B tests.
		const int side = atlas_rect.size.x / 2;
		RoomDepth *cache = nullptr;
		if (light_storage->light_get_shadow_caster_mask(base) == 0xfffff && side > 0 && side <= 1024) {
			const uint64_t frame = RSG::rasterizer->get_frame_number();
			RoomDepth *slot = nullptr;
			for (RoomDepth &item : room_depth) {
				if (item.light == p_light) {
					// Another view can submit a different atlas resolution in
					// this frame. Never free a queued pass's texture or validity flag.
					slot = item.frame == frame && item.size != side ? nullptr : &item;
					break;
				}
				if ((!item.light.is_valid() || item.frame != frame) && (!slot || item.frame < slot->frame)) {
					slot = &item;
				}
			}
			if (slot && (slot->light != p_light || slot->size != side)) {
				if (slot->texture.is_valid()) {
					RD::get_singleton()->free_rid(slot->texture);
				}
				*slot = RoomDepth();
				RD::TextureFormat tf;
				tf.format = light_storage->get_cubemap_depth_format();
				tf.texture_type = RD::TEXTURE_TYPE_2D_ARRAY;
				tf.width = tf.height = side;
				tf.array_layers = 6;
				tf.usage_bits = RD::TEXTURE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | RD::TEXTURE_USAGE_CAN_COPY_FROM_BIT | RD::TEXTURE_USAGE_CAN_COPY_TO_BIT;
				slot->texture = RD::get_singleton()->texture_create(tf, RD::TextureView());
				slot->light = p_light;
				slot->size = side;
			}
			if (slot && slot->texture.is_valid()) {
				slot->frame = frame;
				cache = slot;
			}
		}
		if (cache) {
			PagedArray<RenderGeometryInstance *> fixed, live;
			fixed.set_page_pool(&room_pool);
			live.set_page_pool(&room_pool);
			Vector<Pair<uint64_t, uint64_t>> keys;
			for (uint32_t i = 0; i < p_instances.size(); i++) {
				RenderGeometryInstance *inst = p_instances[i];
				if (inst->room_live) {
					live.push_back(inst);
				} else {
					fixed.push_back(inst);
					keys.push_back(Pair<uint64_t, uint64_t>(inst->room_id, inst->room_version));
				}
			}
			// BVH traversal order can change as the player moves.
			keys.sort();
			RoomDepth::Face &face = cache->faces[p_pass];
			const uint64_t version = light_storage->light_get_version(base);
			bool reuse = face.valid && face.transform == light_transform && face.projection == light_projection && face.version == version &&
					face.lod == p_lod_distance_multiplier && face.threshold == p_screen_mesh_lod_threshold && face.casters == keys;
			if (reuse) {
				reuse = RD::get_singleton()->texture_copy(cache->texture, render_texture, Vector3(), Vector3(), Vector3(side, side, 1), 0, 0, p_pass, p_pass) == OK;
			}
			if (!reuse) {
				face.valid = false;
				face.transform = light_transform;
				face.projection = light_projection;
				face.version = version;
				face.threshold = p_screen_mesh_lod_threshold;
				face.lod = p_lod_distance_multiplier;
				face.casters = keys;
				APPEND_FIXED
				// Save after drawing opaque depth, before any live silhouette.
				auto &pass = scene_state.shadow_passes[scene_state.shadow_passes.size() - 1];
				pass.room_cube = render_texture;
				pass.room_depth = cache->texture;
				pass.room_side = side;
				pass.room_layer = p_pass;
				pass.room_valid = &face.valid;
			}
			if (live.size()) {
				APPEND_LIVE
			}
			static const bool trace_room = OS::get_singleton()->get_environment("SLIME_ROOM_STATS") == "1";
			if (trace_room) {
				if (p_pass == 0) {
					cache->reused = cache->live_faces = 0;
				}
				cache->reused += reuse;
				cache->live_faces += live.size() != 0;
				if (p_pass == 5) {
					print_line("ROOM_DEPTH ", p_light.get_id(), " side ", side, " reused ", cache->reused, " live ", cache->live_faces);
				}
			}
		} else {
			APPEND_NATIVE
		}
		// SLIME_LOCAL_END
