## 1. Establish the pilot

- [x] 1.1 Record baseline results for `./verify.ps1 movement`, `./verify.ps1 build_menu` and `./verify.ps1 language` separately. Identify setup, actual inputs and observable outcomes.
- [x] 1.2 Define the feature map and evidence fields once. Check that each route resolves to its existing driver.

## 2. Reuse the verification toolchain

- [x] 2.1 Add focused tests for discovery, invalid routes, read-only diagnostics and unavailable prerequisites.
- [x] 2.2 Implement discovery, diagnostics and single-journey execution with help and JSON results. Reuse the runner and hidden process controls.
- [x] 2.3 Record action evidence and per-run results. Test exit-zero assertion failures, missing proof, output failures and timeout cleanup.
- [x] 2.4 Verify two consecutive runs preserve separate evidence and leave unrelated processes, settings and scratch files untouched.

## 3. Deliver and review the skill

- [x] 3.1 Add and validate the project-local `verify-slime` skill with the pilot map and maintenance procedure.
- [x] 3.2 Follow its instructions from a fresh start for all three journeys. Compare verdicts and observations with the focused baseline and inspect retained evidence after teardown.
- [x] 3.3 Exercise one stale map entry or driver failure in isolation. Check that it cannot produce a pass or change gameplay.
- [x] 3.4 Run focused regression checks and `openspec validate add-slime-verification --strict`. Report coverage gaps and leave acceptance and archival for review.
