using Godot;

namespace Crest.Godot;

// Intern stable shader keys once; the hot paths must not allocate native name wrappers.
internal static class CrestShaderNames
{
    internal static readonly StringName ambient_light = "ambient_light";
    internal static readonly StringName arr = "arr";
    internal static readonly StringName base_mesh_density = "base_mesh_density";
    internal static readonly StringName cascade_data_a = "cascade_data_a";
    internal static readonly StringName cascade_data_b = "cascade_data_b";
    internal static readonly StringName caustics_texture = "caustics_texture";
    internal static readonly StringName crest_time = "crest_time";
    internal static readonly StringName debug_view = "debug_view";
    internal static readonly StringName depth_fog_density = "depth_fog_density";
    internal static readonly StringName diffuse = "diffuse";
    internal static readonly StringName diffuse_grazing = "diffuse_grazing";
    internal static readonly StringName effect_strength = "effect_strength";
    internal static readonly StringName enable_albedo = "enable_albedo";
    internal static readonly StringName enable_clip_surface = "enable_clip_surface";
    internal static readonly StringName enable_foam = "enable_foam";
    internal static readonly StringName enable_sea_floor_depth = "enable_sea_floor_depth";
    internal static readonly StringName enable_shadow = "enable_shadow";
    internal static readonly StringName foam_texture = "foam_texture";
    internal static readonly StringName force_opaque = "force_opaque";
    internal static readonly StringName force_underwater = "force_underwater";
    internal static readonly StringName height_min = "height_min";
    internal static readonly StringName height_range = "height_range";
    internal static readonly StringName ld_albedo = "ld_albedo";
    internal static readonly StringName ld_animated_waves = "ld_animated_waves";
    internal static readonly StringName ld_clip_surface = "ld_clip_surface";
    internal static readonly StringName ld_flow = "ld_flow";
    internal static readonly StringName ld_foam = "ld_foam";
    internal static readonly StringName ld_sea_floor_depth = "ld_sea_floor_depth";
    internal static readonly StringName ld_shadow = "ld_shadow";
    internal static readonly StringName ld_slice_index = "ld_slice_index";
    internal static readonly StringName light_color = "light_color";
    internal static readonly StringName light_dir = "light_dir";
    internal static readonly StringName lod_alpha_black_point_fade = "lod_alpha_black_point_fade";
    internal static readonly StringName lod_alpha_black_point_white_point_fade = "lod_alpha_black_point_white_point_fade";
    internal static readonly StringName meniscus_strength = "meniscus_strength";
    internal static readonly StringName mesh_scale_lerp = "mesh_scale_lerp";
    internal static readonly StringName normals_texture = "normals_texture";
    internal static readonly StringName ocean_center_pos = "ocean_center_pos";
    internal static readonly StringName ocean_level = "ocean_level";
    internal static readonly StringName ocean_scale = "ocean_scale";
    internal static readonly StringName planar_reflection = "planar_reflection";
    internal static readonly StringName planar_reflection_intensity = "planar_reflection_intensity";
    internal static readonly StringName slice = "slice";
    internal static readonly StringName slice_count = "slice_count";
    internal static readonly StringName subsurface_base = "subsurface_base";
    internal static readonly StringName subsurface_colour = "subsurface_colour";
    internal static readonly StringName subsurface_sun = "subsurface_sun";
    internal static readonly StringName subsurface_sun_falloff = "subsurface_sun_falloff";
    internal static readonly StringName u_cutoff = "u_cutoff";
    internal static readonly StringName u_default = "u_default";
    internal static readonly StringName u_mode = "u_mode";
    internal static readonly StringName u_st = "u_st";
    internal static readonly StringName u_tex = "u_tex";
    internal static readonly StringName u_use_tex = "u_use_tex";
    internal static readonly StringName waterline_screen_y = "waterline_screen_y";
}
