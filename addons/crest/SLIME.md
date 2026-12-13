# Native Crest-Godot integration

Source [EthanCS/crest-godot e4b789028a](https://github.com/EthanCS/crest-godot/tree/e4b789028ad2e5f1f6a9d50978df6a11187d22ef/addons/crest) · plugin 0.1.3 · [MIT license](LICENSE)

The imported addon excludes demo and test scenes. Slime instantiates the native runtime classes from [CrestIsland.cs](../../scripts/environment/CrestIsland.cs). No editor plugin registration is required. The renderer uses the game's sun and a baked terrain texture. The playable island feeds the sphere interaction, displacement and foam into its own water material. It keeps GodotOceanWaves for ambient waves and skips independent splash sheets and droplets. The optional full ocean also uses native FFT, reflections and refraction. For low above-water cameras it requests the built-in front shading of folded faces.

## Local compatibility edits

- `CrestOceanRendererFacade.cs` creates the single backend node directly. This keeps both generated game entries free of subscenes.
- `CrestRDCompute.cs` submits the exact number of scalar bytes declared by the shader for Godot 4.7. `CrestFFTCompute.cs` submits five floats for the inverse transform. The padded packing helper stays intact.
- `CrestSphereWaterInteraction.TryGetInjection` applies `_weightUpDownMul` once. `CrestDynamicWavesManager.cs` and `inject_dyn_waves.glsl` omit the redundant vertical multiplier from the push constants. Rebuild the assembly together with this shader change.
- The project targets the installed Godot 4.7.2 SDK and .NET 10. Build with `dotnet build SlimeGame.csproj` or the Mono editor.

See [Water](../../docs/modules/water.md) for the playable switch and visual probes.
