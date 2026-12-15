# Simulation data port

These tasks measure reference fidelity only. Their numbering and dependencies apply within the reference port. Unfinished examples and camera matching do not block island gameplay. The source files and shared data are listed in the [design](design.md#source-map). Each task records the relevant source settings and the Godot bindings it creates.

See the [runtime record](implementation.md) for the implemented portion of each open task. Open items include input adapters, format and timing differences.

## 1. Inputs and shared state

- [x] 1.1 Data owner — inventory the supplied 5.10.0 settings, serialized assets, references, defaults and overrides in the source map. Flag unresolved references.
- [ ] 1.2 Runtime owner — after 1.1, port the layer registry, cascade transforms, resource formats, history and frame scheduling in the Godot water runtime. Trace which buffers each pass reads and writes.

## 2. Simulation layers

- [ ] 2.1 Field owner — after 1.2, port Depth, Level and Flow resources and their inputs. Document coordinate conversion and channel units.
- [ ] 2.2 Interaction owner — after 2.1, port the sphere input and Dynamic Waves kernels. Trace the history read, simulation step and input writes.
- [x] 2.3 Spectrum owner — after 1.2, port the spectrum resources, FFT initialization, time evolution and inverse transforms. Map source octave controls to their GPU bindings.
- [ ] 2.4 Composition owner — after 2.2 and 2.3, port Animated Waves, flow sampling, cascade combination and level packing. Identify the composed displacement and level channels.
- [ ] 2.5 Foam owner — after 2.4, port foam inputs and the persistent foam update. Trace the source and destination slices.
- [ ] 2.6 Field owner — after 2.5, port Absorption, Scattering, Clip and Albedo resources, including shoreline color inputs. Record the fallback values for disabled layers.
- [ ] 2.7 Shadow owner — after 2.6, port camera-dependent shadow data and its history. Identify the two shadow channels and their update weights.

## 3. Data access

- [ ] 3.1 Query owner — after 2.7, port the displacement, flow and depth providers. Document which frame and position each result represents.
- [x] 3.2 Runtime owner — after 3.1, connect the producers and consumers in the source order. Finish the source-to-Godot map and list any gaps.

## 4. Windows integration

- [x] 4.1 Render owner — after 3.2 use the main device in crest_simulation.gd, publish shared arrays through crest_publish.glsl, and bind them in crest_host.gd. Check the driver, sample callbacks and both launch modes with tools/check_crest_panel.gd. The original matched views predate isolation.
- [x] 4.2 UI owner — after 4.1 connect crest_panel.gd to crest_preview.gd through the GM Sea button. Verify live wind, octave edits and Wakes reset with tools/check_crest_panel.gd on D3D12.

## 5. Restore source features for reference comparisons

- [x] 5.1 Host owner — after 4.2, isolate the graphical launch in islet_graybox.gd and gen/islet.gd. Check the generator, active material and camera nodes with tools/check_crest_panel.gd.
- [x] 5.2 Import owner — after 1.1, resolve inherited Water.shadergraph properties and package textures in tools/import_crest_data.py. Import locally and check the Wakes overrides.
- [ ] 5.3 Physics owner — after 3.1 and 5.1, finish FloatingObject and sphere bindings in crest_floating.gd and crest_contacts.gd. Verify hull pitch, probe locations, cargo and slime across entries and exits.
- [ ] 5.4 Surface owner — after 2.6, 2.7 and 5.2, finish the Surface HLSL passes in crest_surface.gdshader. Check normals under flow, volume lighting, foam, caustics and source material variants.
- [ ] 5.5 Camera owner — after 5.4, finish WaterReflections and UnderwaterRenderer in crest_camera.gd and crest_volume.gdshader. Check both sides of the waterline and reflection clipping.
- [ ] 5.6 Integration owner — after 5.3–5.5, verify source scenes and editors against the provided package, including lake and storm behavior. Keep the previous captures historical.
- [x] 5.7 Import owner — after 5.2, resolve nested overrides and Waterfall inputs in tools/import_crest_data.py and crest_source_inputs.gd. Check eight source configurations and the Waterfall origin on DX12.
- [x] 5.8 Physics owner — after 5.1, connect the align-normal option in crest_floating.gd and crest_contacts.gd. Run the tilted hull probe with both models.
- [x] 5.9 UI owner — after 5.7, connect local area controls and renderer slots in crest_panel.gd and crest_presets.gd. Verify flow area restoration and rejected invalid data in tools/check_crest_panel.gd.

## 6. Source scene integration

- [x] 6.1 Import owner — after 5.7, resolve managed reference edits, controller references and model scale in tools/import_crest_data.py. Check sample flags, fallback spectrum and cameras in tests/test_crest_data.gd.
- [x] 6.2 Host owner — after 6.1, generate package worlds in scripts/gen/crest_scene.gd and bind the launcher switch. Check Main and Stylized depth, Wakes motion, Ripples acceleration and Waterfall inputs.
- [x] 6.3 Physics owner — after 6.2, bind source rigid bodies and colliders in crest_scene_body.gd. Check ten in-water bodies and the moving container clip.
- [x] 6.4 Editor owner — after 5.9, expose local presets in crest_water_preset.gd. Exercise Inspector property read, write and reload in tools/check_crest_panel.gd.
- [ ] 6.5 Example owner — after 6.2 and 6.3, complete all individual renderer and animation effects in the Examples selector. Verify per-effect behavior beyond scene loading.
- [ ] 6.6 Render owner — after 6.2, finish camera geometry, waterline and oblique reflection clipping. Check the source camera paths above and below water.

## 2026-12-15

Historical record only. Open tasks are retired without acceptance or changes to adopted specifications.
