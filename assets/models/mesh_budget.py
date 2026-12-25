"""Geometry budgets for procedural model builders, in metres and triangles."""
from math import acos, ceil, isfinite, tau


def arc_segments(radius, span=tau, *, tolerance, multiple=1):
    """Bound the radial error of a circular chord, rounding up for symmetry."""
    if not (0 < tolerance < radius and isfinite(radius) and 0 < span <= tau):
        raise ValueError("Invalid arc or radial tolerance")
    if not isinstance(multiple, int) or multiple < 1:
        raise ValueError("Expected a positive segment multiple")
    angle = 2 * acos(1 - tolerance / radius)
    return ceil(span / angle / multiple) * multiple


def check_triangles(counts, budgets):
    """Validate evaluated meshes, including modifiers, before publishing a stream."""
    for name, (baseline, limit) in budgets.items():
        actual = counts.get(name, 0)
        print(f"TRIANGLES {name} {baseline} -> {actual} "
              f"({actual / baseline - 1:+.1%}), limit={limit}")
        if not 0 < actual <= limit:
            raise ValueError(f"{name}: expected 1..{limit} triangles, got {actual}")
