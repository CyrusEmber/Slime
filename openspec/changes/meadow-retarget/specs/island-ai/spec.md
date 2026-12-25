## ADDED Requirements

### Requirement: Procedural quadruped retargeting
The fawn and red fox SHALL share a movement-driven stepping pattern mapped to their own generated leg geometry.

#### Scenario: Turn in place
- **WHEN** the actor turns without translating
- **THEN** alternating feet lift and change horizontal placement while supporting feet resist sliding within reach

#### Scenario: Depart and stop
- **WHEN** committed movement starts and stops
- **THEN** feet swing, land and recover to a stable stance without moving the actor root

#### Scenario: Independent poses
- **WHEN** two actors use the same generated geometry
- **THEN** they share mesh resources and retain independent joint poses and contact points

#### Scenario: Transfer weight
- **WHEN** the supporting diagonal changes during a turn or walk
- **THEN** the trunk shifts and rises with the step, the head and tail roots follow their attachments, and planted feet retain their contacts
- **AND** the trunk settles upright after movement ends
