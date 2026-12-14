"""Wet/dry feasibility trial on an east beach transect exported by probe_wake swell."""
import argparse
import json
from pathlib import Path

import numpy as np

G, DX, DT = 9.81, 1 / 16, 1 / 120


def trial(bed, incoming, moving):
    # World cells with a moving offshore boundary.
    bottom = np.maximum(bed, -(1.35 ** 2 / G))
    h = np.maximum(-bottom, 0)
    q = np.zeros_like(h)
    start = 0
    rest = h.sum() * DX
    budget = peak = last = 0.0
    for frame in range(16 * 120):
        t = frame * DT
        edge = int(round(2 - 2 * np.cos(t * 2))) if moving else 0
        if edge != start:
            if edge > start:
                budget -= h[start:edge].sum() * DX
            else:
                q[edge:start] = 0
                h[edge:start] = -bottom[edge:start]
                budget += h[edge:start].sum() * DX
            start = edge
        # Specify the incoming characteristic and let the outgoing pulse escape.
        depth = -bottom[start]
        amplitude = np.interp(t, np.arange(len(incoming)) * 0.05, incoming, right=0)
        u = q[start] / max(h[start], 1e-6)
        c = np.sqrt(G * depth)
        eta = amplitude + 0.5 * (h[start] - depth - u * depth / c)
        z = np.r_[bottom[start], bottom[start:], bottom[-1]]
        height = np.r_[depth + eta, h[start:], 0]
        velocity = np.r_[(2 * amplitude - eta) * c / depth,
                         q[start:] / np.maximum(h[start:], 1e-6), 0]
        # Hydrostatic reconstruction preserves still water at a bed step.
        top = np.maximum(z[:-1], z[1:])
        left = np.maximum(0, height[:-1] + z[:-1] - top)
        right = np.maximum(0, height[1:] + z[1:] - top)
        a, b = velocity[:-1], velocity[1:]
        speed = np.maximum(abs(a) + np.sqrt(G * left), abs(b) + np.sqrt(G * right))
        mass = 0.5 * (left * a + right * b - speed * (right - left))
        pressure = 0.25 * G * (left ** 2 + right ** 2)
        momentum = pressure + 0.5 * (left*a*a + right*b*b - speed*(right*b - left*a))
        outflow = momentum[1:] - 0.5 * G * left[1:] ** 2
        inflow = momentum[:-1] - 0.5 * G * right[:-1] ** 2
        h[start:] -= (DT / DX) * np.diff(mass)
        q[start:] -= (DT / DX) * (outflow - inflow)
        budget += DT * (mass[0] - mass[-1])
        if h.min() < -1e-8 or not np.all(np.isfinite(h)) or speed.max() * DT > DX:
            raise ValueError("unstable shelf step")
        q[h < 0.0002] = 0
        q *= np.exp(-0.24 * DT)
        last = max(0.0, bed[h > 0.001].max())
        peak = max(peak, last)
    return dict(runup_m=float(peak), residual_runup_m=float(last),
                balance_m2=float(h[start:].sum() * DX - rest - budget),
                remaining_speed_mps=float(np.max(abs(q) / np.maximum(h, 0.0002))))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("metrics", type=Path)
    source = json.loads(parser.parse_args().metrics.read_text())
    bed = np.asarray(source["shelf_m"])
    incoming = np.array([r["model_y_m"] for r in source["beach"]])
    # Preserve incoming peaks. Ramp the first and last quarter second to still water.
    edge = np.arange(len(incoming))
    pulse = incoming * np.minimum(1, np.minimum(edge, edge[::-1]) / 5)
    print(json.dumps({"rest": trial(bed, incoming * 0, False),
                      "sheltered": trial(bed, incoming * np.hanning(len(incoming)), False),
                      "fixed": trial(bed, pulse, False),
                      "moving": trial(bed, pulse, True)}, indent=2))
