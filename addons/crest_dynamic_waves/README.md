# Crest dynamic wave trial

[Source revision](https://github.com/EthanCS/crest-godot/tree/e4b789028ad2e5f1f6a9d50978df6a11187d22ef) · [MIT notice](LICENSE)

`interaction.glsl` combines the wave update from [update_dyn_waves.glsl](https://github.com/EthanCS/crest-godot/blob/e4b789028ad2e5f1f6a9d50978df6a11187d22ef/addons/crest/shaders/sim/update_dyn_waves.glsl) and the horizontal force from [inject_dyn_waves.glsl](https://github.com/EthanCS/crest-godot/blob/e4b789028ad2e5f1f6a9d50978df6a11187d22ef/addons/crest/shaders/sim/inject_dyn_waves.glsl). The radius and force scaling follow [CrestSphereWaterInteraction.cs](https://github.com/EthanCS/crest-godot/blob/e4b789028ad2e5f1f6a9d50978df6a11187d22ef/addons/crest/csharp/CrestSphereWaterInteraction.cs). No C# scene or ocean renderer is required.

Slime dispatches one 60 Hz step after the current solver. Two 256 × 256 RGBA16F textures alternate on a moving 16 m grid. Each pair of channels stores height and vertical velocity. RG carries fine ripples at a minimum wavelength of two cells. BA carries the bow at the configured shallow-water speed, slowing in shallows. Both use the same window shift, velocity backtrace, bed mask and 0.9 per second damping.

The contact centre, effective radius, horizontal speed and load come from the deformed skin. The detail and bow weights are 0.28 and 2.0. The bow force spans 0.72 contact radii with a two-cell minimum. Enabling the bow disables the old radial push. The flow solver retains the tangential current, braking, rotation, breaking foam and droplet impacts.

After the corrector, the Crest pass writes combined surface height and the existing discharge and foam into the reusable predictor texture. The renderer, rim and support probes read that texture. The next flow step starts from its own uncombined state to prevent double counting. The host clears both wave maps on sleep.

Both bands run by default with the island material and GodotOceanWaves. Set `SLIME_LEGACY_BOW=1` for detail only or `SLIME_LEGACY_FLANKS=1` for the original radial push and flank packets.
