"""Keep sky collection intact while skipping the weather key in one view."""


def apply_shelter(root, sources, reverse):
    render = root / "servers/rendering"

    def swap(path, old, new):
        text = sources[path].decode() if path in sources else path.read_text(encoding="utf8")
        if text.count(old) + text.count(new) != 1:
            raise ValueError(f"Check sheltered sun in {path.name}")
        sources[path] = (text.replace(new, old) if reverse else text.replace(old, new)).encode()

    # The high field must match exactly. Probes commonly use all 32 bits.
    def sheltered(layers, casters):
        return f"(({layers} & 0xfff00000u) == 0x100000u && {casters} == 0xfffffu)"

    cull = render / "renderer_scene_cull.cpp"
    key = "RSG::light_storage->light_directional_get_sky_mode(E->base) == RSE::LIGHT_DIRECTIONAL_SKY_MODE_SKY_ONLY"
    tag = sheltered("p_camera_data->visible_layers", "RSG::light_storage->light_get_shadow_caster_mask(E->base)")
    swap(cull, key + ")) {", f"({key} ||\n\t\t\t\t\t\t{tag}))) {{")

    storage = render / "renderer_rd/storage_rd/light_storage.cpp"
    key = "light->directional_sky_mode == RSE::LIGHT_DIRECTIONAL_SKY_MODE_SKY_ONLY"
    tag = sheltered("p_render_data->scene_data->camera_visible_layers", "light->shadow_caster_mask")
    swap(storage, key + ") {", f"{key} ||\n\t\t\t\t\t\t{tag}) {{")
    energy = "light_data.energy = sign * light->param[RSE::LIGHT_PARAM_ENERGY];"
    fade = """// SLIME_SHELTER_FADE
				// Partial exposure keeps the native cascades active until fully covered.
				const uint32_t exposure = p_render_data->scene_data->camera_visible_layers >> 20;
				if ((exposure & 0xf01u) == 1u && light->shadow_caster_mask == 0xfffffu) {
					light_data.energy *= float(exposure >> 1) / 127.0f;
				}"""
    old = energy + "\n\n\t\t\t\tif (RendererSceneRenderRD"
    swap(storage, old, energy + "\n\t\t\t\t" + fade + "\n\n\t\t\t\tif (RendererSceneRenderRD")
