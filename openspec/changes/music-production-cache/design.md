## Decisions

The shared Python layer owns file fingerprints, cache integrity, storage reporting and safe publication. Each recipe declares its own inputs, renderer and outputs. Water uses separate stages for complete orchestral parts, sampled instruments, the A27 mix and the A28 edits. Render into a scratch tree. Use the existing renderer checks and compare both A28 files to documented digests before restoring missing files. Never replace a different local master.

Keep optional cache entries local, one current result per stage. Only explicit cache entries may be discarded. Preserve historical files at their original paths using reversible filesystem compression after a verified trial. Unknown files remain protected. Include the MuseSampler binary and the actual Muse Strings or Muse Woodwinds files in each affected stage's cache key.

Stage missing files on the destination volume. Verify them all before publishing complete files without overwriting existing paths. Identify reviews by the sorted set of relative paths and hashes. Reuse an older WAV-keyed directory only when its full manifest matches.

## Verification

Run focused unit tests for invalidation, corruption, missing dependencies and overwrite protection. Exercise cold and warm builds, verify both masters and compare historical bytes and allocated space.
