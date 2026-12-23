## Design

The engine's SSR is scene-wide and sees opaque geometry via the depth prepass. A screen-reading material such as the gel is in the transparent queue. Keep environment SSR for scene content and add an isolated main-camera character pass after transparency. Avoid screen reads in shared opaque materials.

The generator supplies the exact transforms for paving. A separate viewport renders only the live cage skin and the receiver mask from the main viewpoint. The compositor tests reflected rays against that buffer and takes colour from visible character pixels. Roughness, scene depth and upward normals gate receivers. Keep actor and receiver pixel sets disjoint. The camera controller owns resources independently of the hardware passes. Keep the original off and on settings and add scene-only comparison.

The Island water camera continues to use Crest's mirror, which can see shore geometry outside the main view. The optional mode reuses the previous texture and matching clip plane for at most one frame with a fixed view. A sampled wave displacement of up to 1 cm is allowed, decreasing to zero as the eye approaches the water. The existing switch, imported schedules and other profiles keep their behaviour.

## Street puddles

Tag only generated paving through MultiMesh custom data. The stone shader combines per-block height and a fixed world-space depression field with the existing sheltered liquid and snow history. Roughness, attenuation and normal changes feed both Forward+ and the existing street composite. Share the splash seed and weather clock with rain rings. Keep a small history of grounded contact positions and ages on the street batch for expanding, damped waves. The wetness history owns evaporation. No ocean simulation, geometry or collision changes are needed.

## Optional street reflection probe

Use Godot Forward+ to mix a box-projected ReflectionProbe with native SSR coverage before the existing street composite. Keep the new mode opt-in. Split the generated paving batch by mesh key while retaining identical meshes, poses, materials and collision. Give only the paving a dedicated reflection receiver bit that survives the RT lamp override. Anchor a single probe to the active street from the lane recipe. Cache the capture across camera turns and request a new one on significant changes of light, weather or street location.

## Verification

For scene detail, reuse Godot 4.7.2's hierarchical SSR hits and roughness mip selection in the paving composite. Preserve the original opaque scene shading where no hit is available. Keep the live skin mask in both scene modes to exclude the visible player. Apply the extra player reflection only in combined mode. Limit history to the scene component, validate the previous paving depth after camera reprojection and restrict reuse on motion. Discard history on disable, resize or cuts. Check both stationary and moving street views.

Use normal forward input to reach the paved high street. Compare identical jump, yaw, dry, rain and night views and measure GPU costs separately for scene SSR, character coverage and the island mirror. Verify switching, wetness and camera restoration.

Count actual mirror update requests for a stationary and panning shoreline camera. Exercise clipping above and below the surface and on re-enable.
