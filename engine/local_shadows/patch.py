"""Pinned Forward+ cube depth overlay. Restore stock anchors before reapplying."""
from pathlib import Path
import re

HERE = Path(__file__).parent


def apply_local(root, sources, reverse):
    render = root / 'servers/rendering'
    fc = render / 'renderer_rd/forward_clustered/render_forward_clustered.cpp'

    def edit(path, anchor, block, *, replace=False):
        text = sources[path].decode() if path in sources else path.read_text(encoding='utf8')
        tag = re.search(r'SLIME_(\w+)_BEGIN', block)[1]
        pattern = rf'^\t*// SLIME_{tag}_BEGIN\n.*?^\t*// SLIME_{tag}_END\n'
        text = re.sub(pattern, lambda _: anchor if replace else '', text, flags=re.S | re.M)
        if text.count(anchor) != 1 or f'SLIME_{tag}_' in text:
            raise ValueError(f'Check {tag} in {path.name}')
        if not reverse:
            text = text.replace(anchor, block.rstrip() + '\n' + ('' if replace else anchor))
        sources[path] = text.encode()

    edit(render / 'renderer_geometry_instance.h', '\tvirtual ~RenderGeometryInstance() {}\n', """
	// SLIME_CASTER_BEGIN
	uint64_t room_id = 0;
	uint64_t room_version = 0;
	bool room_live = true;
	// SLIME_CASTER_END""".lstrip('\n'))
    push = '\t' * 6 + 'shadow_data.instances.push_back(static_cast<InstanceGeometryData *>(instance->base_data)->geometry_instance);\n'
    tail = '\t' * 5 + '}\n\n' + '\t' * 5 + 'RSG::mesh_storage->update_mesh_instances();\n' + '\t' * 5 + 'RSG::light_storage->light_instance_set_shadow_transform(light->instance, cm, xform, radius, 0, i, 0);\n'
    edit(render / 'renderer_scene_cull.cpp', push + tail, """
						// SLIME_CUBE_BEGIN
						auto *geometry = static_cast<InstanceGeometryData *>(instance->base_data);
						auto *caster = geometry->geometry_instance;
						caster->room_id = instance->self.get_id();
						caster->room_version = instance->version;
						// Gel updates a vertex texture and custom bounds, without a skeleton.
						caster->room_live = geometry->material_is_animated || instance->mesh_instance.is_valid() ||
								instance->custom_aabb ||
								// A fixed MultiMesh bound bypasses the AABB notification when a
								// resident moves. A visible prefix may change independently too.
								(instance->base_type == RSE::INSTANCE_MULTIMESH &&
										(RSG::mesh_storage->multimesh_get_custom_aabb(instance->base) != AABB() ||
												RSG::mesh_storage->multimesh_get_visible_instances(instance->base) != -1)) ||
								(instance->base_type != RSE::INSTANCE_MESH && instance->base_type != RSE::INSTANCE_MULTIMESH);
						shadow_data.instances.push_back(caster);
""".lstrip('\n') + tail + '\t\t\t\t\t// SLIME_CUBE_END', replace=True)
    edit(render / 'renderer_rd/storage_rd/light_storage.cpp',
         'uint32_t LightStorage::get_cubemap_depth_usage_bits() {\n\treturn RD::TEXTURE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | RD::TEXTURE_USAGE_SAMPLING_BIT;\n}\n',
         """// SLIME_TRANSFER_BEGIN
uint32_t LightStorage::get_cubemap_depth_usage_bits() {
	return RD::TEXTURE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | RD::TEXTURE_USAGE_SAMPLING_BIT |
			RD::TEXTURE_USAGE_CAN_COPY_FROM_BIT | RD::TEXTURE_USAGE_CAN_COPY_TO_BIT;
}
// SLIME_TRANSFER_END""", replace=True)
    edit(fc.with_suffix('.h'), '\tvoid _render_shadow_begin();\n',
         '\t' + (HERE / 'cache.h.inc').read_text(encoding='utf8').lstrip())
    edit(fc.with_suffix('.h'), '\t\t\tbool clear_depth;\n', """
			// SLIME_SAVE_BEGIN
			RID room_cube;
			RID room_depth;
			int room_side = 0;
			int room_layer = 0;
			bool *room_valid = nullptr;
			// SLIME_SAVE_END""".lstrip('\n'))
    native = '_render_shadow_append(render_fb, p_instances, light_projection, light_transform, zfar, 0, 0, reverse_cull_face, false, false, use_pancake, p_lod_distance_multiplier, p_screen_mesh_lod_threshold, Rect2(), false, true, true, true, p_render_info, p_viewport_size, p_main_cam_transform);'
    block = (HERE / 'pass.cpp.inc').read_text(encoding='utf8').lstrip()
    block = block.replace('APPEND_FIXED', native.replace('p_instances', 'fixed'))
    block = block.replace('APPEND_LIVE', native.replace('p_instances', 'live').replace('false, true, true, true,', 'false, false, false, true,'))
    edit(fc, '\t\t' + native + '\n', '\t\t' + block.replace('APPEND_NATIVE', native), replace=True)
    anchor = '\t\t_render_list_with_draw_list(&render_list_parameters, shadow_pass.framebuffer, shadow_pass.clear_depth ? RD::DRAW_CLEAR_DEPTH : RD::DRAW_DEFAULT_ALL, Vector<Color>(), 0.0f, 0, shadow_pass.rect);\n'
    edit(fc, anchor, '\t\t// SLIME_STORE_BEGIN\n' + anchor + """		if (shadow_pass.room_valid) {
			const int side = shadow_pass.room_side;
			*shadow_pass.room_valid = RD::get_singleton()->texture_copy(shadow_pass.room_cube, shadow_pass.room_depth,
					Vector3(), Vector3(), Vector3(side, side, 1), 0, 0, shadow_pass.room_layer, shadow_pass.room_layer) == OK;
		}
		// SLIME_STORE_END""", replace=True)
    anchor = 'RenderForwardClustered::~RenderForwardClustered() {\n'
    edit(fc, anchor, '// SLIME_RELEASE_BEGIN\n' + anchor + """	for (RoomDepth &item : room_depth) {
		if (item.texture.is_valid()) {
			RD::get_singleton()->free_rid(item.texture);
		}
	}
	// SLIME_RELEASE_END""", replace=True)
