# Model storage

Run `python tools/model.py audit` for registered media, versions and sources. Keep lowercase IDs and aliases. Read merged settings with Model.load or manifest_data.

- `ref/models/<model>/reference.json` records sources and SHA-256. Keep designs in artwork/, registration data in registration/ and local deliveries with materials in originals/<part>/. Use whole/ for base models and ref/models/shared/ for shared designs.
- `production/models/<model>/model.json` lists parts. Each independent unit uses parts/<part>/ or assembly/. Its part.json holds the current selection. Shared armor uses one source with named collections. Keep Godot runtime paths and UIDs in assets/.
- `history/vN/` contains version.json and screenshots. Preserve crops, evidence IDs, pose, side, frame, hashes and dependencies. Review slots v1/v2 are not model numbers.
- Keep `latest/`, `history/`, evidence and review files local. Generate previews only on manual request. Only adoption updates tracked Blender projects and game GLBs. Never force-stage local media.
- For motion clips, commit only the latest take explicitly accepted by the user for each clip. A newer draft does not replace that selection. Update one stable tracked path per clip. Keep intermediate takes, alternate exports, previews and capture workspaces local. Before committing, verify the staged path and animation against the accepted take. Acceptance alone does not authorize a Git commit.
- `production/.local/<model>/<part>/` holds the independent draft and earlier numbered snapshots, including rejected candidates. The newest snapshot lives in `latest/` until superseded. Resolve a revision through `snapshot_path`. Back up local history, originals and unsaved work independently. Never auto-prune, overwrite snapshots or use writable hard links for drafts.

Create a draft on the board or with `python tools/model.py version draft hero1 hands v5`. Check unsaved work first. Save normally and submit explicitly using [capture](capture.md). Never infer selection from timestamps or version numbers.

Use board actions or `python tools/model.py version <action> <model> <part> vN`. Actions are draft, recover, discard, adopt, preview and video. Recovery creates a new candidate while retaining any existing draft. Selection needs user confirmation and is separate from aesthetic acceptance and game export. Incomplete or unverified snapshots remain view-only. Never auto-repair or run legacy migration scripts during review.
For migrated versions missing stills, context also checks `evidence/vN/index.json` under the part (see ashen_dawn/greave_l v6). Pin the snapshot, camera and images by SHA-256. Identify the art source explicitly. Keep local renders separate from calibrated history.
For a confirmed defective source, record the reason in known_defect on its files entry in reference.json, including known duplicate deliveries. Exclusion follows the path until the corrected replacement is confirmed. Never infer a defect from missing evidence alone.
