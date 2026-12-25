## Why
Playable worlds compute a million bed samples on the main thread before slot selection. A restored swimmer also needs a real water query before physics resumes.

## What Changes
- Overlap the playable bed calculation with independent world construction.
- Gate entry on local water support except inside the dry birth chamber.

## Impact
Playable GPU worlds and survival journal handoff. No changes to save format, resolution, generation rules or headless buoyancy.
