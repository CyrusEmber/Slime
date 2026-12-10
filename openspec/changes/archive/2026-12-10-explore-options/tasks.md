# Tasks

## 1. Apply the workflow

- [x] 1.1 Link `AGENTS.md` to the approach-selection spec and keep the option comparison and confirmation rules there. Verify the link and run `openspec validate explore-options --strict`.
- [x] 1.2 Keep the routine-fix and parameter-only paths in the spec and the visual round commands in `docs/playbook.md`. Verify the documented round-record and promotion behaviour with `python tests/test_round.py`.
- [x] 1.3 Update the proposal and stale playbook guidance. Check the local references and run `python tools/doc_drift.py`.

## Workflow follow-up

- After acceptance, archive the change and update the `AGENTS.md` link to `openspec/specs/approach-selection/spec.md`.
