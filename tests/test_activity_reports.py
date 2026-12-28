import json
from pathlib import Path
import tempfile
import unittest

from tools import activity_route as route
from tools import shore_report as shore
from tools import performance_range as regression


def traversal():
    meta = {"seed": 2485, "terrain_seed": 76, "protocol": 2, "frames": len(route.LABELS) * 6}
    labels = [[i * 6, name] for i, name in enumerate(route.LABELS)]
    frames = [[10000 + i, 6, -.1, 2, 0, 0, -1, 0, 1, 2, i] for i in range(meta["frames"])]
    frames[1][5:7] = [1, 0]
    frames[4][0] = 70000
    return "\n".join(["ROUTE_META " + json.dumps(meta), "ROUTE_MARKERS " + json.dumps(labels),
                      "ROUTE_FRAMES " + json.dumps(frames), "PASS_ACTIVITY_ROUTE=true"])


class RouteTests(unittest.TestCase):
    def test_shore_isolated_frames_and_water_timestamps(self):
        meta, markers, frames = route.parse(traversal())
        meta.update(diagnostics="shore", scale=1, rate=60, msaa=2, size="(3840, 2160)")
        begin, turn, end = [markers[i][0] for i in (3, 4, 5)]
        rows = [dict(frame=i, stage="bank" if i < turn else "dry", contact=begin+2 <= i < turn+3,
                     draw_compiles=33 if i == begin else 0, steps=1, physics_us=4200, render_cpu=2,
                     air=i == begin, air_width=3840, air_gpu=-1, air_cpu=-1, draws=170, shadows=44,
                     depth=-0.5, drops=0, sheltered=True, mirror=False)
                for i in range(begin, end)]
        gpu = [[begin, 80, {"Total": 2.5}], [turn, 84, {"Total": 3.5}]]

        def recording():
            return "\n".join(["ROUTE_META " + json.dumps(meta), "SHORE_ROWS " + json.dumps(rows),
                              "SHORE_GPU " + json.dumps(gpu), *traversal().splitlines()[1:]])

        result, data, _ = shore.analyze(recording())
        self.assertEqual(result["bank_dry"]["compiles"], 33)
        self.assertEqual(result["bank_dry"]["physics_ms_per_step"], 4.2)
        self.assertIsNone(result["bank_dry"]["air_gpu"])
        self.assertEqual(result["water"]["Total"][1], 3)
        self.assertEqual([x["frame"] for x in result["transitions"]], [begin, begin+1, begin+2, turn, turn+3])
        self.assertEqual(data[-1]["tick"], frames[end-1][-1])
        meta["dry_control"] = True
        with self.assertRaises(ValueError):
            shore.analyze(recording())
        meta["dry_control"] = False
        with self.assertRaises(ValueError):
            route.parse(recording())
        for invalid in [recording().replace('"scale": 1', '"scale": 0.75'),
                        recording().replace('"air_width": 3840', '"air_width": 128'),
                        recording().replace('"Total": 2.5', '"Total": -1'),
                        recording().replace('"frame": 19', '"frame": 18'),
                        recording().replace('"contact": true', '"contact": false')]:
            with self.assertRaises(ValueError):
                shore.analyze(invalid)
        rows[-1]["contact"] = True
        with self.assertRaises(ValueError):
            shore.analyze(recording())
        failed, saved, _ = shore.analyze(recording(), retain_failed=True)
        self.assertFalse(failed["exit_verified"])
        self.assertTrue(saved[-1]["contact"])
        rows.pop()
        with self.assertRaises(ValueError):
            shore.analyze(recording())

    def test_memory_separate_from_timing(self):
        rows = [dict.fromkeys(route.MEMORY_COUNTERS, 0) | {"stage": label, "renderer_bytes": 1234, "tick": i}
                for i, label in enumerate(route.MEMORY_STAGES)]

        def recording(samples):
            data = {"environment": {"seed": 2485}, "samples": samples}
            return "ROUTE_RESIDENCY " + json.dumps(data) + "\nPASS_ACTIVITY_RESIDENCY=true"

        log = recording(rows)
        self.assertEqual(route.parse_residency(log)["samples"], rows)
        with self.assertRaises(ValueError):
            route.parse(traversal() + "\n" + log)
        for invalid in (log + "\n" + traversal(), log + "\n" + log, recording(rows[:-1]),
                        recording([dict(r, renderer_bytes=0) for r in rows]), recording([None, *rows[1:]])):
            with self.assertRaises(ValueError):
                route.parse_residency(invalid)
        for bad in ({"reserved_gpu": 1, "peak_gpu": 1}, {"static_bytes": -1}, {"tick": 0},
                    {"renderer_bytes": None}, {"cpu": 42, "peak_cpu": 41}):
            with self.assertRaises(ValueError):
                route.parse_residency(recording([*rows[:-1], rows[-1] | bad]))

    def test_replay_and_missing(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "route"
            result = route.write_report(path, route.parse(traversal()), {("dry", 0, 0, 0, "W")})
            cells = result["heatmap"]
            self.assertEqual({r["coverage"] for r in cells}, {"missing", "sparse", "sampled"})
            slow = next(r for r in cells if r.get("peak_ms") == 70)
            self.assertEqual((slow["x"], slow["direction"], slow["peak"], slow["first"]), (-1, "N", 4, 2))
            self.assertIn("70.0", (path / "heatmap.md").read_text("utf8"))
            with self.assertRaises(FileExistsError):
                route.write_report(path, route.parse(traversal()))

    def test_repeat_same_visit(self):
        parsed = route.parse(traversal())
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "sample"
            table = route.write_report(path, parsed, {("dry", 100, 0, 0, "N")})["heatmap"]
            index = next(i for i, row in enumerate(table) if row.get("peak_ms") == 70)
            env, row, peak = route.select(path, index)
            self.assertEqual(peak[0], 70000)
            self.assertEqual(row["event"], route.EVENTS["spawn"])
            calls = []

            def repeat(seed, terrain):
                calls.append((seed, terrain))
                return route.parse(traversal())

            result = route.replay(env, row, repeat)
            self.assertEqual(calls, [(2485, 76)])
            self.assertEqual((result["frame"], result["delta_ticks"]), (4, 0))
            self.assertEqual(result["peak"], peak)
            with self.assertRaisesRegex(ValueError, "settings changed"):
                route.replay(dict(env, scale=0.5), row, repeat)
            with self.assertRaisesRegex(ValueError, "missed"):
                route.replay(env, dict(row, direction="SE"), repeat)
            with self.assertRaisesRegex(ValueError, "measured"):
                route.replay(env, next(r for r in table if not r["samples"]), repeat)
            with self.assertRaises(ValueError):
                route.select(path, -1)
            frames = parsed[-1]
            frames[4][0] = 99000
            (path / "frames.json").write_text(json.dumps(frames), "utf8")
            with self.assertRaisesRegex(ValueError, "different frame"):
                route.select(path, index)

    def test_peak_stays_in_matched_visit(self):
        meta, labels, frames = route.parse(traversal())
        row = next(r for r in route.report(meta, labels, frames)["heatmap"] if r.get("peak_ms") == 70)
        frames[0][0] = 93000  # same place, different visit
        result = route.replay(meta, row, lambda *_: (meta, labels, frames))
        self.assertEqual(result["cell_peak"], 0)
        self.assertEqual((result["observed"]["first"], result["observed"]["last"]), (2, 5))
        self.assertEqual(result["peak"][0], 70000)
        self.assertEqual(result["observed"]["samples"], 4)
        with self.assertRaises(ValueError):
            route.parse(traversal() + "\n" + traversal())

    def test_stall_or_incomplete(self):
        for old, new in [("true", "false"), ("bank", "stuck"), ('"frames": 60', '"frames": 62'),
                         ('[6, "climb"]', '[0, "climb"]'), ("10000", "-1"), ("10000", "null"),
                         ('[6, "climb"]', '[6.5, "climb"]'), (", 2, 3]", ", 2, 0]")]:
            with self.subTest(old=old), self.assertRaises(ValueError):
                route.parse(traversal().replace(old, new))


def sample(i, *costs, **kw):
    return dict(case="game", env=["driver", "gpu"], commit=f"{i:040x}",
                samples=[{"gpu": x} for x in costs], **kw)


class RangeTests(unittest.TestCase):
    def setUp(self):
        self.runs = [sample(i, value, value, value) for i, value in enumerate([10, 10, 12, 13])]

    def test_confirmed_interval(self):
        calls = []

        def replay(row):
            calls.append(row)
            return row.copy()

        data = regression.locate(self.runs, "gpu", replay)
        self.assertEqual(calls, self.runs[1:3])
        self.assertFalse(data["uncertain"])
        self.assertEqual(data["last_good"], calls[0]["commit"])
        self.assertEqual(data["first_bad"], calls[1]["commit"])

    def test_noise_failure_and_drift(self):
        for unknown in [sample(1, 8, 10, 13), sample(1, error="build"), sample(1, dirty=True),
                        dict(sample(1, 15, 15, 15), env=["different GPU"])]:
            data = regression.locate([self.runs[0], unknown, self.runs[2]], "gpu", lambda row: row)
            self.assertTrue(data["uncertain"])
            self.assertEqual(data["last_good"], self.runs[0]["commit"])

        def failed(_row):
            raise RuntimeError("unsupported revision")

        self.assertFalse(regression.locate(self.runs, "gpu", failed)["confirmed_bounds"])
        self.assertTrue(regression.locate([*self.runs, sample(4, 10, 10, 10)], "gpu", lambda r: r)["reversal"])
        self.assertTrue(regression.locate(self.runs, "gpu")["uncertain"])
        with self.assertRaises(ValueError):
            regression.locate([sample(0, 10, 11, 14), self.runs[2]], "gpu")

    def test_invalid_samples_and_concurrent_runs(self):
        for row in (dict(self.runs[0], samples=[{}] * 3), sample(1, 0, 1, 2),
                    sample(1, 1, True, 1), sample(1, 1, 1, float("nan")), sample(1, 1, 1, 1, concurrent=True)):
            with self.subTest(row=row), self.assertRaises(ValueError):
                regression.locate([row, self.runs[2]], "gpu")
            data = regression.locate([self.runs[0], row, self.runs[2]], "gpu", lambda r: r)
            self.assertTrue(data["uncertain"])
            self.assertIn(data["trace"][1]["state"], ["missing", "concurrent"])

    def test_report_neighbors_are_not_always_parent_and_child(self):
        good, bad = self.runs[1:3]
        for parents in ([], [self.runs[0]["commit"]], [good["commit"], self.runs[0]["commit"]]):
            data = regression.locate(self.runs, "gpu", lambda r: dict(r, parents=parents))
            self.assertTrue(data["confirmed_bounds"])
            self.assertTrue(data["uncertain"])
            self.assertIsNone(data["direct_change"])
        data = regression.locate(self.runs, "gpu", lambda r: dict(r, parents=[good["commit"]]))
        self.assertEqual(data["direct_change"], bad["commit"])
        self.assertIsNone(regression.locate(self.runs, "gpu", lambda r: r)["direct_change"])
