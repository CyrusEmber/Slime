# One part at a time

1. Check the chosen draft, parent and unsaved edits. Keep snapshots immutable. Only if visual evidence is needed, use `python tools/model.py context <model> <part> --brief --skip-originals --views front` with the requested view and revision. Omit `--skip-originals` only for relevant, safe source geometry or fit checks.
2. Skip excluded sources. Prefer an accurate matching original for geometry only when it helps the edit. Verify the part, side, design, scale and orientation first. Registration alone does not establish a match. revision_source describes the recorded revision. Its images may differ from a newly supplied original. Use only relevant inspect-glb measurements, e.g. sections and curvature for a rim or thickness for a shell. Reuse unchanged measurements.
3. If no suitable original is available, continue from the working mesh, design and relevant images. Report uncertainty where it matters. Ask only if ambiguity changes the intended edit. For joint fit with a reliable source use `--focus fit` with available anchors and sections. Inspect gaps and mirrored evidence. Never claim unverified dimensions.
4. Edit with the builder or Blender MCP. Preserve confirmed anchors and check the changed region and its neighbors. For requested captures follow the steps below before editing. Record used evidence IDs on release.

For Hero1 armor, see the [Hero1 modeling guide](../../../../ref/models/hero1/artwork/Hero1-建模方案.md).

## Runtime geometry and collision

- Measure evaluated triangles per changed component before and after optimization. For procedural arcs use `assets/models/mesh_budget.py` with a radial tolerance in metres. Preserve break edges, openings, material boundaries and attachment points. Run `check_triangles(counts, budgets)` on evaluated counts before writing the runtime export. Each budget is a pair of baseline and maximum triangles. For other pipelines use their corresponding export checks.
- Classify player contact and camera obstruction separately. For accessible enclosures use a low-detail proxy that follows intact walls while leaving intended routes open. Check both blocked and open directions in play, including the camera and return path. Count proxy triangles separately.
- Compare the same views at gameplay distance and close range for silhouette, glass highlights, seams and clearance. Round-trip the saved source and check the baked asset. Report measured changes separately from any frame-time measurements.

## Only for requested screenshots

Reuse matching shots. Otherwise capture the actual starting state including pending edits before changing geometry, then the candidate. Use fresh `screenshots/review/<YYYYMMDD-HHMMSS-subject-change>/v1` and `v2` folders with matching PNG names. Preserve older rounds.

For isolated left greaves use the following command per saved state. If Blender is absent from PATH, replace the leading blender in PowerShell with `& "E:/SteamLibrary/steamapps/common/Blender/blender.exe"` when installed there. Profiles are `ashen_dawn/greave_l` (v5 ribs) and `hero1/greave_l`.

```
blender -b --disable-autoexec "<isolated.blend>" --python-exit-code 1 -P tools/model_part_capture.py -- ashen_dawn/greave_l "screenshots/review/<round>/v1" --view front
```

Repeat `--view` for additional views (front, oblique, side, inner, back). Omit only for all five. Local side and world left may differ. For other parts reuse a dedicated renderer or add a profile aligned to the long axis and facing direction. Lock orthographic center, axes, scale, crop, lighting, seed and resolution. Keep assemblies in character coordinates. Label world art and GLB projections separately. `context --frame local` only affects sections.

Only for requested local turntables append `--ffmpeg "<encoder>"` to both commands. Locate it with `python -c "import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())"`. Match timing and speed.

Inspect paired images and any requested playback. Retry failures and report gaps or misalignment. Never replace a missing baseline with the candidate. For a draft run `python tools/model.py pair "<before>/Front.png" "<candidate>/Front.png" "<new-output>.png"` with optional `--crop X Y W H`. Compare the same region against the pinned design. Decide the next edit from visible differences. Continue from the chosen working copy and reuse its matching shot as the next baseline. `current` refers to the selected release and will not follow draft edits. Refresh only changed inputs.
