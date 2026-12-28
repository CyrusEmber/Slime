"""Limit the visible geometry list only. Keep native light, GI and caster paths."""


def apply_visibility(root, sources, reverse):
    render = root / "servers/rendering"

    def change(path, anchor, result):
        text = sources[path].decode() if path in sources else path.read_text(encoding="utf8")
        if text.count(result) == 1:
            text = text.replace(result, anchor)
        if text.count(anchor) != 1:
            raise ValueError(f"Check room visibility in {path.name} at {anchor.strip()}")
        sources[path] = (text if reverse else text.replace(anchor, result)).encode()

    source = render / "renderer_scene_cull.cpp"
    header = source.with_suffix(".h")
    include = '#include "renderer_scene_cull.h"\n'
    change(source, include, include + '#include "../../../../modules/slime_jolt/slime_room_view.h"\n')
    # The depth-only offscreen camera's unlit attachments have no receivers
    # for cascades or local-light maps. The main camera still casts shadows.
    air_include = '#include "../../../../modules/slime_jolt/slime_air_view.h"\n'
    # The room header can be removed by reverse above. Anchor independently.
    anchor = '#include "servers/rendering/rendering_light_culler.h"\n'
    change(source, anchor, anchor + air_include)
    site = "p_screen_mesh_lod_threshold, p_window_output_max_value, true, r_render_info);"
    change(source, site, site.replace("true,", "!SlimeAirView::unshaded(p_viewport),"))
    field = "\tstruct CullData {\n"
    change(header, field, field + "\t\tconst AABB *room_bounds = nullptr;\n\t\tRID room_only;\n")
    site = "\t\tcull_data.cam_transform = p_camera_data->main_transform;\n"
    change(source, site, site + """		// SLIME_COLOR_PVS. Workers join before the stack snapshot is destroyed.
		AABB room_bounds;
		if (p_viewport.is_valid() && !p_reflection_probe.is_valid() && p_camera_data->view_count == 1 &&
				SlimeRoomView::read(p_viewport, cull_data.cam_transform, p_camera_data->main_projection, room_bounds, cull_data.room_only)) {
			cull_data.room_bounds = &room_bounds;
		}
""")
    old = "\t" * 5 + "if (keep) {\n" + "\t" * 6 + "cull_result.geometry_instances.push_back(idata.instance_geometry);\n"
    new = """					// Never change keep, LAYER_CHECK, or off-screen shadow collection.
					const bool room_skip = keep && cull_data.room_bounds &&
							!(idata.flags & InstanceData::FLAG_IGNORE_OCCLUSION_CULLING) &&
							(base_type == RSE::INSTANCE_MESH || base_type == RSE::INSTANCE_MULTIMESH) &&
							(!cull_data.room_only.is_valid() || idata.instance->self == cull_data.room_only) &&
							!cull_data.scenario->instance_aabbs[i].in_aabb(*cull_data.room_bounds);
					if (keep && !room_skip) {
						cull_result.geometry_instances.push_back(idata.instance_geometry);
"""
    change(source, old, new)
