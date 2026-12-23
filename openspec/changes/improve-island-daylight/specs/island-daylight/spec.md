## ADDED Requirements

### Requirement: Current diffuse sky
Island water SHALL sample the current diffuse sky without waiting for a stable hour or downloading a panorama.

#### Scenario: Repeated seeks
- **WHEN** day and night alternate on successive samples
- **THEN** the water receives the corresponding finite diffuse contribution immediately, including while the sky reflection is still filtering

### Requirement: Lighting across the day
The island SHALL preserve its 18:00 key and distinguish dawn from sunset, limit midday exposure and keep the moon continuous through midnight.

#### Scenario: A fixed clear shoreline
- **WHEN** the clock visits 06:00, noon, 18:00 and midnight
- **THEN** dawn is cooler than sunset, noon exposure is lower than at sunset and the moon remains dimmer than the evening sun
- **AND** there is only one directional shadow caster and shadows remain disabled when selected

### Requirement: Wind-driven atmosphere
Sky and cloud attenuation SHALL share wind displacement, cover and celestial direction and preserve repeatable fixed shots.

#### Scenario: Hold and seek
- **WHEN** wind displacement is held and the same time and weather are restored
- **THEN** the same cloud field and lighting inputs are restored without wall-clock drift
- **AND** the solar cloud shadow fades at the light handoff
