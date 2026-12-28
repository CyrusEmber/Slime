## Decisions
CrestPreview owns registrations, timing, rendering submission and deferred delivery. Native code selects and copies the ordered batch, packs the GPU coordinates, decodes the private completion snapshot, then validates samples against live generations on the main thread. No persistent native state or cross-thread access to live registrations. Reject inconsistent record counts before touching a result.

## Verification
Compare mixed centre and detailed positions, fields, normals, timestamps and velocities against the reference. Exercise stale results, query limits and real GPU readbacks. Compare matched captures and timings.
