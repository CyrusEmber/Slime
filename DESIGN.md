# Slime Soft-Body Game — Design Document

> Version: v0.5
> Status: M1–M3 reached
> Project path: `E:\Slime`
>
> Phase-two and phase-three plans, the M1–M3 measured records and the change log
> live in `docs/archive/design-m1-m3.md`. Current implementation state is in
> `docs/modules/`.

---

## 0. One-line goal

Build a **slime character game that feels good**: it squashes, bounces, dents when poked, and pushes objects. Physical realism serves feel; this is not a general-purpose soft-body engine.

---

## 1. Core principles

Order is fixed: **game feel → technical approach → own low-level solver**. Do not advance a level until the previous one passes.

| Principle | Practice |
| --- | --- |
| Prototype first | No complete game up front, only a playable scene |
| Prefer existing tech | Godot `SoftBody3D` + Jolt Physics |
| No over-engineering | No XPBD, FEM or volume constraints ahead of need |
| Physics first | Validate that real soft-body deformation holds up |
| Feel first | Make the slime fun before chasing precision |
| Small iterations | One core feature at a time, commit when done |
| Stay replaceable | Decouple simulation from character control so either can be swapped |

**No shared module before there is a second consumer.**

**Anti-patterns (explicitly forbidden)**:

- Designing a perfect architecture, plugin framework or event bus up front.
- Writing a custom soft-body solver up front.
- Final art, shaders or audio mixing up front.
- Reserving abstraction layers for "might be useful later".

---

## 2. Tech stack

### 2.1 Phase-one selection

| Item | Choice | Note |
| --- | --- | --- |
| Engine | Godot 4.7.2 stable | Lock to the installed minor version |
| Renderer | Forward+ | Needs soft body and quality materials; not Compatibility |
| Language | GDScript | No C# or GDExtension yet |
| Physics | Jolt Physics | `physics/3d/physics_engine = "Jolt Physics"` |
| Soft body | `SoftBody3D` | Built-in option |
| Modeling | Blender | Sphere only, subdivision as the main knob |
| Version control | Git | Small commits |
| AI assistance | Codex / ChatGPT | API lookup and boilerplate |

### 2.2 Deliberately excluded

- Custom XPBD solver
- C++ GDExtension
- ONNX / reinforcement learning
- Complex shaders (basic translucency only)
- Multiplayer
- Heavy frameworks (state-machine framework, DI, ECS)

**Admission rule**: a technology enters only when the decision table in section 3 points at it, and only with the specific validated failure it solves attached.

---

## 3. When to write your own XPBD

**Default answer: don't.** Locate the symptom, then follow the table.

| Symptom | Order of handling |
| --- | --- |
| Deformation not obvious enough | Tune `linear_stiffness`, mesh subdivision, precision |
| Body collapses easily | Tune `pressure_coefficient`, precision, mesh quality |
| Local poke looks wrong | Try custom local constraints / local displacement first, then custom constraints |
| Volume cannot be retained | Study a volume constraint (an approximation in GDScript is acceptable first) |
| Collision unstable | Improve collision shape, margin, solver parameters, timestep |
| Built-in system hits a fundamental limit | Only then evaluate a custom XPBD |

**Admission criteria for a custom solver (all must hold)**:

1. A clear, reproducible failure case exists, and every remedy above has been exhausted.
2. That failure directly affects a feature already accepted.
3. Acceptance criteria for the custom approach can be written (otherwise there is no way to judge whether it is worth it).

---

## 4. Open questions

- Final mesh subdivision (decide after measuring frame rate; the generator now takes it as an argument).
- How `SoftBody3D` and Jolt actually behave together in the current version (must be measured, not assumed).
- How the camera should handle collisions.
- Whether per-point pinning (`set_point_pinned`) is usable for crawl anchors in 4.7.
