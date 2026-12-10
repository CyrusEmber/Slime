# Design

## Context

The proposal changes how the assistant makes and verifies decisions in this repository. The workflow takes effect through the root `AGENTS.md`, which the assistant reads on each turn.

## Decisions

- Link from `AGENTS.md` to the approach-selection spec. Keep requirements and acceptance scenarios together in the spec.
- Use the repository's Done definition for checks and the playbook for visual round commands. Keep current tuning values in their owning configuration and evidence in the round index.

## Verification

Verify that the root instructions lead to the workflow spec and that the playbook links resolve. Validate the change and exercise the existing round-tool tests for the documented evidence and promotion steps.
