---
name: build-the-lever
description: Use a rerunnable tool to perform or verify nontrivial edits, migrations, analyses and checks, including one-off work. Skip obvious small edits.
---

# Build the Lever

Choose the smallest command that lets someone independently repeat the work or check the claim.

- Look for a relevant test, generator or diagnostic first. Run it if sufficient. Extend its existing interface before adding a separate script. A focused regression test can be the whole tool.
- Establish the expected result for one representative case independently. For example, manually trace one unreachable spawn before trusting a sampler across seeds. Compare the tool with that case before scaling up.
- Make inputs explicit and results concise. For batch writes, preview the scope and verify on a safe sample that a second run leaves the result unchanged or safely refuses to reapply. For checks, exercise a known failure and confirm a nonzero exit.
- Run the tool on the actual task. Keep reusable checks beside related tools and temporary probes in project scratch. If the conclusion needs later review, preserve a runnable check or a recipe using existing commands.
- Report the rerun command, relevant inputs and observed result. Identify any judgment that still needs playtesting.
