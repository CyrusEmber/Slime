using Godot;
namespace Crest.Godot;

// Immutable native dictionary keys; reuse their Variant ownership across frames.
internal static class CrestDataKeys
{
    internal static readonly Variant amplitude = "amplitude";
    internal static readonly Variant angle_deg = "angle_deg";
    internal static readonly Variant blend_mode = "blend_mode";
    internal static readonly Variant blend_source = "blend_source";
    internal static readonly Variant blend_target = "blend_target";
    internal static readonly Variant displacement_iterations = "displacement_iterations";
    internal static readonly Variant feather_enabled = "feather_enabled";
    internal static readonly Variant feather_width = "feather_width";
    internal static readonly Variant fixed_velocity = "fixed_velocity";
    internal static readonly Variant flip_x = "flip_x";
    internal static readonly Variant flip_z = "flip_z";
    internal static readonly Variant height_offset = "height_offset";
    internal static readonly Variant heights_only = "heights_only";
    internal static readonly Variant mode = "mode";
    internal static readonly Variant order = "order";
    internal static readonly Variant phase = "phase";
    internal static readonly Variant pos = "pos";
    internal static readonly Variant primitive = "primitive";
    internal static readonly Variant primitive_inverse = "primitive_inverse";
    internal static readonly Variant radius = "radius";
    internal static readonly Variant rect_center = "rect_center";
    internal static readonly Variant rect_half_size = "rect_half_size";
    internal static readonly Variant sea_level_offset = "sea_level_offset";
    internal static readonly Variant shadow_value = "shadow_value";
    internal static readonly Variant strength = "strength";
    internal static readonly Variant texture = "texture";
    internal static readonly Variant tint = "tint";
    internal static readonly Variant wavelength = "wavelength";
}
