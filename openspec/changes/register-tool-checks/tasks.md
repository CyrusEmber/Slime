## 1. Remove orphans

- [ ] 1.1 Confirm no reference to `tests/check_metrics.py` or
      `tests/shoot_scene.gd` outside those files.
- [ ] 1.2 Delete both files and their `.uid` companions if present.

## 2. Document the contract

- [ ] 2.1 Add the assertion channels, the `PASS_` naming rule and the
      headless / GPU boundary to `docs/ai/windows.md`.
- [ ] 2.2 Note that `data/metric_targets.json` is the only target file.
- [x] 2.3 Record the measured suite cost and its conditions in
      `docs/ai/verification-cost.md`.
- [ ] 2.4 Link the cost record from `docs/ai/windows.md`.

## 3. Verification

- [ ] 3.1 Run `./verify.ps1 -Quick` and confirm the Python suite still passes
      without either file.
- [ ] 3.2 Run a named headless case and a `capture.py` GPU check to confirm
      both paths are unaffected.
- [ ] 3.3 Run `openspec validate register-tool-checks --strict`.
- [ ] 3.4 Re-measure the full suite on a quiet tree before using any recorded
      figure as a regression baseline.
