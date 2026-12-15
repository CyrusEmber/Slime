# water-slime-deformation Specification

## Purpose
Limit folding while preserving the water form’s softness, landing and squeeze response.

## Requirements

### Requirement: Local resistance to sharp folds

The playable water form SHALL resist local creases without forcing a spherical silhouette or adding net propulsion.

#### Scenario: Smooth deformation

- **WHEN** the body translates or flattens smoothly within the local bend tolerance
- **THEN** the fold response applies no corrective impulse

#### Scenario: Local indentation

- **WHEN** a point bends sharply inward relative to its neighbors
- **THEN** the correction acts against the crease and balances its impulse across the neighboring points

### Requirement: Recovery and squeeze traversal

The default water form SHALL recover from movement and compression while retaining intentional squeeze traversal.

#### Scenario: Flat-floor replay

- **WHEN** a full-size body settles, charges a jump, lands, moves under Ctrl for two seconds and rests for two seconds
- **THEN** the shell has no persistent inward-facing patches at rest or after recovery
- **AND** the jump rises more than 0.35 m and squeezing moves the body more than 1 m

#### Scenario: Narrow passage

- **WHEN** the player squeezes through the existing physical slot
- **THEN** the body clears the passage in fewer than 900 ticks with at most 0.06 m wall overlap
- **AND** after release its width increases by more than 0.15 m

#### Scenario: Entering water away from the world origin

- **WHEN** a new water body starts submerged at rest
- **THEN** the first world-space sample preserves the supplied launch velocity
- **AND** the body can float, dive and return to the surface

### Requirement: One-sided bend resistance in the glass tunnel

The water form SHALL resist sharp inward creases along welded edges even under confinement. Smooth outward bends SHALL receive no hinge impulse.

#### Scenario: Under the transparent roof

- **WHEN** the player holds Ctrl and moves forward along the tunnel camera route
- **THEN** the body clears the roof within the existing traversal budget
- **AND** the replay reports the maximum inward angle and number of edges bent inward beyond 90 degrees
- **AND** the median count under the roof is at most two edges and the largest inward angle stays below 150 degrees in the reference replay

#### Scenario: After leaving the tunnel

- **WHEN** the player releases movement and Ctrl after clearing the roof
- **THEN** the final half second of a two-second recovery has no persistent crease exceeding 90 degrees

#### Scenario: Sideways movement under a low roof

- **WHEN** the water form reaches the tunnel midpoint, holds Ctrl and left for four seconds, releases Ctrl while moving right and presses Ctrl again while sliding diagonally
- **THEN** the center reaches both sides at least 0.30 m from the centerline and advances more than 0.35 m along the wall
- **AND** the shell retains at least 85% of its volume at the start of sideways movement
- **AND** after four seconds against the left wall, points within 0.06 m of the wall span at least 0.75 m along it
