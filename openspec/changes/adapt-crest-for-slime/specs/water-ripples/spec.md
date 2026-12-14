## ADDED Requirements

### Requirement: Free waves detach from deforming contacts

Waves SHALL be generated at the moving wetted footprint, propagate independently after release and attenuate with distance. Contacts from different bodies SHALL coexist through steering, braking and overlap.

#### Scenario: A juvenile crosses an adult's turning wake
- **WHEN** a swimming slime turns 90 degrees, coasts and stops while a smaller slime crosses its previous path
- **THEN** the old ridge continues on its earlier heading, the new ridge follows actual displaced water and the trailing flow can overtake the stopping body
- **AND** each contact remains identifiable and neither object's reset deletes the other's travelling waves

#### Scenario: Compare short and long components
- **WHEN** a broad impulse with short ripples propagates from deep water toward a shelf
- **THEN** the long gravity-wave packet advances ahead of the shorter gravity-wave packet over the agreed gameplay distance and the shoaling front responds to the bed
- **AND** tracked packet separation exceeds the measurement uncertainty at the declared observation time and both positions and amplitudes are recorded against fixed landmarks

### Requirement: Foam and secondary water share the surface

Foam from wave compression, shallow breaking and body contact SHALL move and decay with local flow. Crown geometry, spray, bubbles and returning drops SHALL use the same moving boundary as the body.

#### Scenario: Enter at an angle and emerge
- **WHEN** a slime strikes the surface obliquely, submerges and rises
- **THEN** a connected crown lifts from the first wet edge, breaks into directional droplets and folds into outgoing waves
- **AND** submerged bubbles drift and rise to the moving surface before disappearing
- **AND** a returning drop large enough to disturb the surface creates a single local ripple at impact

#### Scenario: Release the input in a current
- **WHEN** the slime stops pushing through the stream and the surface continues moving
- **THEN** existing foam leaves the source with the current, breaks up and fades while outgoing waves remain visible
- **AND** no stationary particle emitter keeps producing contact foam after separation

### Requirement: Contact capacity preserves important interactions

The provider SHALL declare a contact and query budget, protect the player and nearby active contacts, and reduce or merge lower-priority samples by physical footprint before exceeding capacity. Overflow SHALL be observable and independent of submission order.

#### Scenario: Saturate the interaction budget
- **WHEN** the player, juveniles, props and rain exceed the declared capacity and the same frame is replayed in reverse submission order
- **THEN** the player retains the same response within declared tolerances and nearby bodies retain representative contacts
- **AND** merged contributions preserve the accepted bodies' total forcing without multiplying it
- **AND** the report identifies accepted, merged and omitted inputs by priority and no body disappears solely because it arrived last

### Requirement: Secondary effects have physical sources

Wave compression, shallow breaking, body shear, crown breakup and submerged air release SHALL be distinguishable in controlled replays. Ambient spray SHALL follow active breaking crests. Detached drops SHALL be separate from continuous foam and carry no duplicate primary impact.

#### Scenario: Isolate foam sources
- **WHEN** a breaking offshore crest, a shallow front and a turning contact are replayed separately with other sources held inactive
- **THEN** new foam coincides respectively with compressed wave faces, the moving front and local shear or convergence
- **AND** removing each source leaves only transported decaying foam in the isolated patch

#### Scenario: Compare a quiet contact and a strong impact
- **WHEN** the same slime eases into the water and then enters at the existing strong-impact fixture speed
- **THEN** the quiet contact has no energetic crown and the strong entry releases beads from the visible lip
- **AND** rising bubbles stop at the actual surface and each qualifying large returning drop has one impact location and time

#### Scenario: Break a crest without a body
- **WHEN** an offshore crest breaks beside a smooth wave with no object or rain source
- **THEN** spray originates on the breaking crest and subsides with it while the smooth wave remains free of spray
