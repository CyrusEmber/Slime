## ADDED Requirements

### Requirement: The user can compare viable approaches before choosing

On request to explore, or when an open choice materially affects gameplay, performance or maintenance, the assistant SHALL research external sources, preferring official docs, original implementations and published measurements relevant to the project. It SHALL present viable approaches with materially different trade-offs, explain how each works here and link its sources. It SHALL recommend a viable approach and explain the deciding trade-off, or explain what blocks all approaches.

#### Scenario: Viable approaches have materially different trade-offs
- **WHEN** two water reflection approaches fit the renderer and frame budget and differ in visual quality or performance, and a third is a minor variant
- **THEN** the assistant compares the two distinct approaches and explains which trade-off drives its recommendation

#### Scenario: Only one approach fits
- **WHEN** research identifies one approach compatible with the project's constraints
- **THEN** the assistant presents it and explains the deciding constraint

### Requirement: The user confirms the direction and acceptance criteria together

For an open choice, a material change to behaviour, module contracts or acceptance rules, or a spec-first request, the assistant SHALL present the direction, scope and observable acceptance criteria for one confirmation before prototyping or implementing. It SHALL verify and report against the agreed criteria. It SHALL seek renewed confirmation for material changes to the agreement and run a focused experiment only if an uncertainty could overturn the chosen direction.

#### Scenario: Options change the acceptance rules
- **WHEN** the assistant presents options that would change what counts as a successful visual round
- **THEN** it includes the scope and observable acceptance criteria with the options, and the user's confirmation of an option and its criteria authorizes implementation and verification in the same step

#### Scenario: Acceptance criteria are still open
- **WHEN** the user indicates a preferred direction and a material acceptance criterion is still open
- **THEN** the assistant presents the direction and proposed criteria together and waits for confirmation before implementation

#### Scenario: One uncertainty could change the selection
- **WHEN** the user confirms a direction whose frame cost on the target scene could rule it out
- **THEN** the assistant measures that cost with a focused experiment and requests confirmation of a revised direction and its acceptance criteria if the measurement rules out the agreed direction

#### Scenario: A spec-first request already identifies the fix
- **WHEN** the user asks for a spec to correct a known false pass
- **THEN** the assistant writes a spec with the scope of the fix and the expected failure result, and presents it for one confirmation before implementation

### Requirement: Routine changes use focused verification

For routine implementation with a known approach within the agreed behaviour, module contracts and acceptance criteria, the assistant SHALL proceed directly and verify and report according to the Done definition in `AGENTS.md`. For tuning, it SHALL edit the owning configuration and update the existing tuning record once verification is complete.

#### Scenario: An existing parameter is tuned within the current requirements
- **WHEN** the user requests a change to an existing tuning value within the current behavioural requirements and acceptance criteria
- **THEN** the assistant applies and verifies the change directly and records the result in the round index for visual tuning. Once accepted, the assistant replaces any copied tuning value in an existing spec with a reference to the owning configuration key

#### Scenario: A routine fix touches more than one module
- **WHEN** a routine nonvisual fix touches multiple modules within the agreed behaviour, module contracts and acceptance criteria
- **THEN** the assistant implements it directly and reports the relevant regression check
