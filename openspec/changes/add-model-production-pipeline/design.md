## Context

`tools/hero1_helmet.py` measures GLB bounds and reads a shoulder assembly. Its review script crops design views. `tools/model_board.py` separately infers versions, crops and reference sources. Ashen Dawn greave and shin studies use different reference sets. A folder number alone cannot identify the part, camera or intended design. The two original GLBs have no skins. Hero1 has one mesh and Ashen Dawn has nineteen. Mesh selection and joint estimates need explicit evidence.

## Goals / Non-Goals

Make the same model evidence available to builders, the current assistant and the browser. Preserve each revision's coordinate system and design choices. Reuse measurements and captures across iterations. Keep the browser focused on reviewing results.

This change does not replace runtime assets, authorize uploads, provide automatic rigging, change armor acceptance thresholds or implement other game modules. Video playback covers generated clips. Synchronized video comparison can follow separately.

## Decisions

### 1. Store work by model and revision

Use `assets/models/production/.gdignore` to isolate the whole authoring tree. Keep other Godot import paths intact. The target layout under `assets/models/production/<model>/` is as follows.

```text
model.json
original/                                source GLB and textures
spatial/<baseline>/                      transforms, joints, sections and projections
reference/<design>/original/             design masters
reference/<design>/registered/           calibrated views
reference/<design>/parts/<part>/<view>/ crop, context, mask and registration
parts/<part>/<revision>/                 version.json, model.blend, renders, videos, metrics
assembly/<revision>/                     composition, renders, checks and videos
animation/<clip>/<revision>/             generated motion evidence
archive/                                 retired revision directories
```

The model manifest maps stable IDs to owned files or existing shared sources with content hashes. Retain a shared original once. Never relocate an externally referenced master just to fill an empty folder. A revision records its parent, side, baseline, design, exact dependencies, camera profiles, generation inputs, change summary, checks and media. Use numeric revision ordering. Register completed writes atomically. An incomplete render remains pending. Keep historical evidence reproducible when a newer design becomes the default.

### 2. Establish evidence before reconstruction

Resolve scene hierarchy, units, node transforms and mesh selection before cutting sections. Store the original world transform, canonical transform and inverse. Use millimetres, +X toward character left, -Y forward, +Z up and a documented sole datum. Preserve any legacy height-from-top conversion. Verify the round trip on known landmarks. Record body proportions and local frames from head to feet, including shoulder, elbow, wrist, hip, knee and ankle chains.

Intersect triangles with world horizontal planes and planes perpendicular to the limb. Keep ordered raw loops, disconnected components, holes, exclusions and resampled profiles with source coordinates. Calculate area, centroid, extents, axes and twist only where valid. Retain surface landmarks, ridges, groove boundaries, normals, curvature, attachment surfaces and clearance evidence. Use depth, normal, silhouette, part-ID and landmark projections where useful. Check occlusion and segmentation with the source visible. Keep measured, estimated and manually corrected values separate. Existing sampling resolution and behavioral thresholds remain in force.

Use confirmed space for attachment and motion constraints. Use the selected design for visible silhouette and detail. Store any authorized deviation and its rationale. Resolve conflicts by documenting each view's usable regions and showing the disagreement to the reviewer. An inferred joint remains an estimate until checked. A derived motion envelope records the poses sampled and unresolved constraints.

### 3. Prepare original art once

Register each design set separately. For every declared part and view, store source hash, pixel coordinates, transform to the camera frame, scale quality, anchors, context margin and visibility. Generate the crop and context image directly from source pixels. Preserve masks and occlusion separately. A dedicated shoulder drawing can override its full-body crop without replacing the full-body source. Label mirrored views. Use image coordinates for uncalibrated art.

Key derived data by its actual inputs. GLB analysis depends on geometry, transforms, segmentation, corrections and analyzer version. Art depends on its master, annotations, registration and relevant anchors. Model captures depend on the pinned assembly, pose, camera, lighting, crop and render settings. A design-only change can leave both source projections and model renders valid. Changing an anchor only invalidates dependent registrations, checks and derived views. Keep older evidence available to pinned historical revisions.

### 4. Let the current assistant retrieve local evidence

The proposed command surface uses one local entry point. The examples describe future interfaces.

```powershell
python tools/model.py analyze ashen_dawn
python tools/model.py register ashen_dawn --design silver_hd
python tools/model.py context ashen_dawn greave_l --revision latest --views front,left --focus silhouette,fit
python tools/model.py compare ashen_dawn greave_l --a ref --b latest --view front --mode overlay --opacity 0.5
python tools/model.py assemble ashen_dawn --confirmed
```

A project workflow instruction maps a modeling request to the context command before the assistant edits geometry. The command resolves `latest` or `accepted` once and returns a compact JSON record on stdout. Include the exact revision, baseline, design, view transforms, units, requested constraints, adjacent interface IDs, representative section rows, unresolved issues, provenance and a list of local image paths with roles and captions. Large profiles stay in addressable files. Support a second query for a height interval, feature or additional view. Avoid copying the source meshes or every historical render into the conversation.

For a left greave fit request, the assistant reads the knee and ankle constraints and opens the registered art, GLB projection and working render for the selected views through its image reader. It can inspect the full section data around a conflicting rim. The prompt receives actual images and numeric evidence. A path printed to stdout alone does not establish that the assistant saw the image. Track evidence IDs used in the revision record. If local access or a view is unavailable, identify the gap and limit conclusions to supported regions. No external model endpoint or API key is involved.

### 5. Share comparison and review records

Use the existing board and a shared Python resolver for the CLI, review export and AI context. Resolve A and B against the same explicit design, pose, camera, scale and crop. Prefer a matched recapture of an old revision when available. Keep free visual comparisons available with a mismatch label. Disable physical error claims when registration or calibration is insufficient. Compute silhouette overlap over visible masks and report spatial offsets, angle errors, surface distances and interference separately. Keep pixel differences separate from geometry measurements.

The browser previews the resolved layers locally for responsive opacity control. Export uses the same transforms, alpha handling, background and blend direction. Production operations stay in scripts. Serve registered media by ID on loopback with seekable byte ranges for local video. Test with the existing cloth review clip when available. Keep comparison exports disposable and separate from immutable source images.

The shared progress record contains `id`, `parent`, `title`, `target`, `status`, `versions`, `media`, `changes`, `checks`, `issues`, `accepted_version` and `updated_at`. Model-specific analysis is linked by ID. Derive production, verification and acceptance counts independently from eligible items. Exclude archived revisions from active totals. Preserve a previously accepted revision when a newer candidate appears. The overview shows model progress, latest evidence and pending decisions. Advanced inspection stays in secondary actions.

### 6. Migrate with a reversible inventory

Inventory `output/`, `_backup/model-board/`, relevant art, model sources, generator paths, Godot probes and embedded Blender dependencies. Record source, target, hash, ownership, dependency edges and exceptions. Resolve legacy aliases such as shoulder V4 views stored under V5. Keep ambiguous material visible for classification. Preserve unrelated files and active writes. First index both layouts, then stage a copy, validate source hashes, reopen representative Blender files and compare matched media. Switch producers and consumers together per model. Restore the original mapping if validation fails. Retire the legacy model paths only after acceptance and explicit cleanup authorization. Archive individual revisions only after dependency checks and preserve their restore mapping.

## Risks / Trade-offs

- Multiview art can disagree. Keep per-view confidence and visible regions available during review.
- A single mesh may mix armor and nearby geometry. Inspect section loops and part masks before using derived dimensions.
- A successful script can still produce an unusable image. Verify the actual image handoff and matched browser views separately from unit tests.
- Legacy folders may contain unique files or partially written material. Block destructive cleanup on unresolved entries and preserve rollback evidence.
