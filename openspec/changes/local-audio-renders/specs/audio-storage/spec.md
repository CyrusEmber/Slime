## ADDED Requirements

### Requirement: Local production audio
Git SHALL track only game-referenced audio and retain production recipes. Keep solos, FLAC layers and finished OGG auditions local.

#### Scenario: Remix
- **WHEN** a musician rebuilds a mix
- **THEN** use the instrumental sources and aligned stems without reading a completed WAV mix

#### Scenario: Clean checkout
- **WHEN** no local audition renders exist
- **THEN** game audio has its packaged files and the lab reports missing local layers and the board identifies unavailable auditions without rendering

#### Scenario: Partial recording library
- **WHEN** only some local WAVs are present
- **THEN** the board offers only available recordings for playback

#### Scenario: Missing production inputs
- **WHEN** a reproduction check needs missing recordings
- **THEN** fail with the missing file names before rendering
