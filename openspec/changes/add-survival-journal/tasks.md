## 1. Implementation
- [x] 1.1 Capture the original den and journal input.
- [x] 1.2 Add validated single-slot storage and restore gameplay state.
- [x] 1.3 Add startup choice and bilingual milestone journal.

## 2. Verification
- [x] 2.1 Test resume, corruption recovery, replacement and goals.
- [x] 2.2 Check translations, paired captures and strict specification.
- [ ] 2.3 Player acceptance.

## Evidence

- `test_survival_journal.gd` passed in two headless processes using `-- write <scratch>` and `-- read <scratch>` in the same temporary folder. The test also runs as a single-process round trip without arguments.
- The board found `20261224-232250-survival-journal-f9` with two 45-frame clips at 15 fps and matching Chinese and English views. The journal pauses simulation while the baseline keeps running.
- Language, build menu, foraging, space bag, survival transactions, Phase 3 loop, companion outing, mill foraging and kiln checks passed.
- The existing homestead replay first fails at `tests/test_homestead.gd:193`. Grain grinding reached 0.74258 on the downhill run with both the working scripts and the corresponding HEAD scripts. The recipe, movement and assertions remain unchanged.
