## ADDED Requirements

### Requirement: Water data queries

The explicit Crest 5.10 reference port SHALL expose Crest displacement, flow and depth queries with the source coordinate conventions, filtering and result timing.

#### Scenario: Read the water fields
- **WHEN** a consumer requests water data at a world position
- **THEN** the provider returns the data for that request using the appropriate field, sample scale and source frame
