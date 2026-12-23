## ADDED Requirements

### Requirement: Opt-in hybrid shadows
The gameplay graphics menu SHALL provide an independent default-off hardware ray shadow option and retain raster lighting on unsupported devices or build failure.

#### Scenario: Inspect the same gate at midnight
- **WHEN** the option is enabled on a supported device
- **THEN** static geometry occludes local light on kingdom receivers and the coloured material remains visible
- **AND** disabling the option restores the original material, layer and light masks

#### Scenario: No ray pipeline
- **WHEN** a saved request is loaded without ray tracing support
- **THEN** the renderer stays in its normal mode without constructing an acceleration structure
