## ADDED Requirements

### Requirement: Reflective gel across water
The renderer SHALL preserve enabled player gel screen reflections while providing its deformed depth and colour to Crest.

#### Scenario: Crossing water
- **WHEN** the body or camera crosses the waterline
- **THEN** the reflective material stays active and Crest samples the visible skin depth

#### Scenario: Bounded refresh
- **WHEN** the visible gel occupies a bounded screen rectangle
- **THEN** updating that region and dependent mip levels preserves water coverage compared with a full refresh
