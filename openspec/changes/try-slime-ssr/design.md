## Design

Reuse the depth reconstruction in `slime_jelly.gdshaderinc`. Find the first front-to-back crossing in view space and refine it before accepting a roughness-dependent colour mip. Blend the screen result through Fresnel and wetness after computing cargo, face, frost, oil and contact masks. Retain the existing environment sheen on misses.

The approach borrows hit confidence and screen border handling from FidelityFX SSSR. The current deformed skin supplies ray origins and normals. Scene depth comes from the opaque camera copy. No per-frame soft-body BLAS update is needed.

Expose the effect as a separate F3 setting called `胶体反射` using the original `SlimeSSR` key. It is off by default and saved with the other graphics settings. The island listens for the playable character's form replacement and binds the new gel material. The ordinary depth buffer has no conservative min-depth pyramid here. Use the current deformed front and approximate the rear surface by the live gel bounds. Protect colour and coverage for decals, cargo and optical layers.

Use a paraxial ball-lens estimate per projected axis for a bounded caustic on nearby sand and town surfaces. The rig publishes current skin bounds, gated by daylight and shelter. This local approximation cannot handle intervening geometry.

For off-screen reflections use Godot's native ReflectionProbe. The weather rig owns one local capture on a dedicated receiver layer. The skin's current deformed normal samples it every frame. Recapture is amortized across frames and keyed to motion and lighting. Screen hits still replace a fraction of the surface response. Exclude the expression, cargo and frosted areas from the polished finish.

## Verification

Capture matching hero, water and kingdom views with the setting off and on at 1280×720 and 4× MSAA. Check the soft-body shader parameter, time and weather updates, form respawn, finite image output, and the existing graphics controls. Measure the hero viewport GPU time and inspect the reflection around the slime rim and wet folds.
