## ADDED Requirements

### Requirement: Portable checkout
The project SHALL ship runtime dependencies outside screenshot and build directories and keep the migration with its code and documentation.

#### Scenario: Empty local caches
- **WHEN** the staged tree is checked out without production caches
- **THEN** gameplay checks and board reads can use tracked inputs alone

### Requirement: Resource guard
Quick verification and the installed commit hook SHALL reject tracked production intermediates, generated evidence, non-game audio, build debris and missing runtime references. They SHALL report added or modified files over 20 MiB.

#### Scenario: Forced staging
- **WHEN** an ignored review artifact is added forcibly
- **THEN** a Git commit, including one using --no-verify, fails with its path and preserves the local file

#### Scenario: Incomplete index
- **WHEN** a staged script, shader or adopted model profile requires a file present only in the working directory
- **THEN** reject the commit and identify the missing dependency in the proposed tree

### Requirement: Explicit production recovery
Tools SHALL support manually rebuilding Hero1 intermediates from adopted sources, verify identities, and inventory required music inputs, versions, locations and recovery steps.

#### Scenario: No verified source
- **WHEN** an adopted source cannot be verified
- **THEN** report the affected unit and preserve installed runtime files

### Requirement: Recoverable repository maintenance
Maintenance SHALL back up all refs before removing obsolete binary history and verify preserved branch tips in isolation.

#### Scenario: Interrupted downloads
- **WHEN** stale Git temporary files are identified and inactive
- **THEN** remove only those files and verify repository integrity
