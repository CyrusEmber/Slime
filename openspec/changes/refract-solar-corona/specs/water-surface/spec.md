## ADDED Requirements

### Requirement: Refracted solar corona
The renderer SHALL combine the solar disc, rim, corona and filaments in scene HDR before Crest samples them.

#### Scenario: Total internal reflection
- **WHEN** the camera looks toward a low sun from underwater outside the transmission window
- **THEN** no unbent ring of light remains on the direct solar ray

#### Scenario: Visible solar disc
- **WHEN** the sun is visible through waves or above water
- **THEN** the glow follows the same sampling path as the disc and contributes its original additive brightness once
