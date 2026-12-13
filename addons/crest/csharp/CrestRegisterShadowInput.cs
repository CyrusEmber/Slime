using Godot;
using Godot.Collections;

namespace Crest.Godot;

[Tool, GlobalClass]
public partial class CrestRegisterShadowInput : CrestRegisterLodDataInput
{
    [Export] public int _version { get; set; }
    protected override string CollectionGroup => "crest_shadow_input";
    public Dictionary GetShadowCaster() => new()
    {
        [CrestDataKeys.rect_center] = GetRectCenter(false), [CrestDataKeys.rect_half_size] = GetRectHalfSize(),
        [CrestDataKeys.texture] = RasterizedInput("shadow", CrestInputRasterizer.ValueMode.Coverage),
        [CrestDataKeys.shadow_value] = MaterialFloat("_ShadowValue", 1.0f),
    };
    public override Dictionary GetInjection() => GetShadowCaster();
}
