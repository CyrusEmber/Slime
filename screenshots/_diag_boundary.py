import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tests"))
import check_metrics as c

w, h, p = c._read_png(os.path.join(os.path.dirname(__file__), "round_latest.png"))
g = [c._is_grass(*q) for q in p]

for x in range(40, w, 80):
    run_len, best_end, started = 0, -1, False
    for y in range(h):
        if g[y * w + x]:
            started = True
            run_len += 1
        else:
            if started and run_len >= 8:
                best_end = y - 1
                break
            started = False
            run_len = 0
    sand_start = -1
    if best_end >= 0:
        for y2 in range(best_end + 1, h):
            if c._is_sand(*p[y2 * w + x]):
                sand_start = y2
                break
    brk = p[(best_end + 1) * w + x] if 0 <= best_end < h - 1 else None
    hsv = c._rgb_to_hsv(*brk) if brk else None
    print(
        f"x={x:4d} grass_end={best_end:4d} sand_start={sand_start:4d} "
        f"width={(sand_start - best_end) if sand_start > 0 else '-':>4} "
        f"break_rgb={tuple(round(v, 2) for v in brk) if brk else '-'} "
        f"break_hsv=({hsv[0] * 360:.0f}deg, s{hsv[1]:.2f}, v{hsv[2]:.2f})" if hsv else ""
    )
