using Godot;
using Godot.Collections;

namespace Crest.Godot;

/// Official general Renderer input for the Dynamic Waves simulation.
[Tool, GlobalClass]
public partial class CrestRegisterDynWavesInput : CrestRegisterLodDataInput
{
    [Export] public int _version { get; set; }
    protected override string CollectionGroup => "crest_dyn_waves_input";

    public override Dictionary GetInjection()
    {
        // Material shader parameters remain Material-owned. The renderer path
        // currently supports Add Bump; object/sphere interaction components
        // provide velocity separately.
        var radius = MaterialFloat("_Radius", 3.0f);
        return new Dictionary
        {
            [CrestDataKeys.rect_center] = GetRectCenter(false), [CrestDataKeys.rect_half_size] = new Vector2(radius, radius),
            [CrestDataKeys.amplitude] = MaterialFloat("_Amplitude", 1.0f),
        };
    }
}
