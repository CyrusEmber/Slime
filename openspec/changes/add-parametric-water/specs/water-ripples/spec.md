## ADDED Requirements

### Requirement: Dynamic wave state and flow

The explicit Crest 5.10 reference port SHALL preserve the Crest sphere input, Dynamic Waves update and horizontal Flow field as separate parts of the simulation. Persistent state SHALL follow the source cascade transforms and time steps.

#### Scenario: Advance a simulation slice
- **WHEN** the dynamic wave pass reads a previous slice and a current input
- **THEN** it reads the previous height and vertical speed at the source coordinates and applies the prescribed horizontal flow using the Crest update sequence
