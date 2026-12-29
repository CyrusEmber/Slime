> **最新设计方向（2026-12-29）** 见[从一根小触手到一个族群](../../../docs/design/slime/life-design.md)。本提案及配套场景、任务保留早期独立觅食试验的范围。

## Why

Can a player watch a slime starve, explain why, then invent a better way to live? The player wants to design life directly, discover rules through experiments, automate work and improve efficiency. A useful first test is whether they voluntarily revise a design after it already survives.

## What Changes

- Offer an optional foraging trial in the generated play entry. Fit organs, order instincts, drive the body by hand, then test a fresh copy under those instincts alone.
- Let the player save a working blueprint, change one decision and compare two runs under the same conditions.
- Expose the cost of a decision in the world and in a short energy account. Give the player a second habitat where the first solution may waste energy.

## Capabilities

### New Capabilities

- `slime-blueprints` — author, test, diagnose and reuse a single slime's body and instincts.

## Impact

This proposal tests a design direction. It preserves [third-person survival](../../../docs/design/vision.md), ordinary companions, existing saves and both generated entries. It adds no live-world automation or rewards. The balance between adventure, design, mass deployment and higher-level composition remains open. See [design](design.md) for the proposed experiment and [requirements](specs/slime-blueprints/spec.md) for its observable outcomes.
