## ADDED Requirements

### Requirement: Manual review generation
The board SHALL read existing artifacts without submitting drafts or rendering files on startup, refresh or save.

#### Scenario: Manual request
- **WHEN** the owner requests generation for a configured unit
- **THEN** render its local draft or verified adopted source and keep review outputs local

### Requirement: Adoption controls runtime
Only explicit adoption SHALL replace the official project and associated game exports.

#### Scenario: Candidate or recovered revision
- **WHEN** a revision is submitted, restored or rejected
- **THEN** the game continues to use the previous adopted files

#### Scenario: Failed export
- **WHEN** installation fails during adoption
- **THEN** retain the previous selection and files

### Requirement: Portable adopted assets
Git SHALL track adopted projects, required game GLBs, design references and settings while excluding model histories, drafts and generated review media.

#### Scenario: New checkout
- **WHEN** no local history exists
- **THEN** the board tolerates absent reviews and the game has its adopted assets

### Requirement: Rebuildable design views
The project SHALL track original design drawings and registration metadata. The board SHALL cache derived crops, masks and aligned views only locally. Intermediate model GLBs SHALL stay local.

#### Scenario: Requested design view with no cached files
- **WHEN** a user selects a registered view and the master digest matches
- **THEN** reproduce its transform, mirroring and mask in the temporary cache without publishing a candidate or modifying the master
