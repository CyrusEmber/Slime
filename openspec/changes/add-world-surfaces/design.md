## Decisions
Resolve weapon overrides, individual shape tags, collider tags and terrain samples in that order. Read legacy impact metadata for compatibility. Missing support returns an empty sample. Unknown solids retain the hard fallback. Keep substrate and reference water depth separate.

Use the island patch ellipses and the valley survey in tile-local coordinates. Follow the height map diagonal for roads and paving. Classify the dominant shader bands without reproducing per-pixel noise. Keep world identifiers independent of audio response names.

## Verification
Test real physics rays on one mixed tile, translated tiles, shorelines, split shape owners and a deck. Check body support, removal, tag precedence and existing impact playback.
