## ADDED Requirements

### Requirement: Accountable world modules

The world SHALL assign each production module an explicit state owner, lifetime, trigger, ordering and invalidation contract and SHALL record the actual active route, fallback and evidence. Direct execution, specialized queues and batches are eligible.

#### Scenario: A view is rebound while the original owner remains live

- **WHEN** a hidden actor loses its view, binds a replacement and receives a delayed release from the old binding
- **THEN** the current binding remains valid and the logical owner advances exactly once at the next applicable action point
- **AND** the module record identifies the writer, schedule and tested failure route

#### Scenario: A dedicated system participates in management

- **WHEN** a production order uses a dedicated deadline queue and a station resumes local animation
- **THEN** the order has one owner at each handoff and produces one result
- **AND** evidence of the handoff can establish management independently of batch execution or view-free operation

### Requirement: Coverage by active behavior

The project SHALL report management per production module and data reuse and computation reuse separately per applicable module and capability. Each metric SHALL include its numerator, denominator, scope, exclusions and unresolved cases. Batching and view-free simulation SHALL be reported independently.

#### Scenario: A shared fact still feeds a duplicated calculation

- **WHEN** two consumers use authoritative item records but one still scans the full collection for a local search
- **THEN** that consumer can receive credit for the shared fact and remains incomplete for the shared search
- **AND** the evidence identifies the remaining traversal and the module's local decision rule

#### Scenario: A candidate is disabled or fixture-only

- **WHEN** a prototype passes a replay or a candidate is disabled after a cost regression
- **THEN** production coverage reflects only the running path and exposes the unverified work
- **AND** registration alone cannot qualify a module as managed or a calculation as reused

#### Scenario: The audit scope changes

- **WHEN** a new module goes live or a shared candidate is reclassified as dedicated
- **THEN** the report retains the previous denominator, identifies the affected rows and gives the reason for each scope change
- **AND** unexplained gaps stay visible and an empty denominator reports unavailable

### Requirement: Verifiable removal of duplicated work

The project SHALL verify ownership for every production module and SHALL demonstrate removal of duplicate writes and searches on the active routes. Coverage ratios alone cannot establish completion.

#### Scenario: Reconcile the original audit with the running world

- **WHEN** the shared operations are submitted for acceptance
- **THEN** the resource owner handles all 22 previously external edits and no external module directly mutates loose membership, including through aliases or new sites
- **AND** all five audited searches use the shared local provider and retain their specific decisions
- **AND** each of the 18 flagged relationships identifies removed work or explains a retained local rule, its owner, evidence and revisit condition
- **AND** each shared fact has one authority and any derived copy has an explicit invalidation rule

#### Scenario: An optional experiment stays disabled

- **WHEN** an unsuccessful optional optimization has no changed implementation, measured bottleneck or materially different workload
- **THEN** the verified default can be assessed independently without repeating the experiment
- **AND** the record retains the failed evidence, restart condition and any open migration without awarding reuse or performance credit

### Requirement: Safe observation and local behavior

Diagnostics and shared readers SHALL preserve existing action order, scheduling, random progress and presentation. A module SHALL retain its own eligibility, priorities and interruptions when these differ from other consumers.

#### Scenario: Activity diagnostics and independent AI queries run together

- **WHEN** a replay enables counters and additional read-only queries around a player pickup and a companion decision
- **THEN** player activity, item lighting, ownership, selected targets, random progression and event order match the same replay without those reads
- **AND** observation creates no additional gameplay step or second mutable copy of shared state
