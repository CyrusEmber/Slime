import json
from pathlib import Path
import tempfile
import threading
import unittest
from unittest.mock import patch
from urllib.request import urlopen

from tools import performance as perf
from tools.model_board import server


HEADER = """Godot Engine v4.7.2 - test
Vulkan - Using Device #0: test
DEVICE card (1920, 1080)
"""
ENV = ["engine", "gpu", [1920, 1080], "cpu"]


class PerformanceTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.enterContext(patch.object(perf, "ROOT", self.root))

    def run_fixture(self, number, times, baseline=False, env=ENV, case="game"):
        folder = self.root / perf.HISTORY / str(number)
        folder.mkdir(parents=True)
        with patch.object(perf, "capture", side_effect=[(env, {"frame": t}) for t in times]) as capture:
            self.assertTrue(perf.record(case, folder, {"commit": "a"*40}, baseline))
        self.assertEqual(capture.call_count, len(times))

    def test_route(self):
        line = "PERF valley gate fps=45.1 ms=22.1 median=21 p95=25 p99=31 gpu=10 steps=1.1\n"
        env, metrics = perf.parse("game", HEADER + line + "PASS_VISIT=true", "")
        self.assertEqual(env[2], [1920, 1080])
        self.assertEqual(list(metrics.values()), [21, 25, 31, 10])
        usage = "VRAM peak_mib=2800.5 texture_mib=1900 buffer_mib=600\n"
        _, current = perf.parse("game", HEADER + line + usage + "PASS_VISIT=true", "")
        self.assertEqual(current["显存峰值 MiB"], 2800.5)
        self.assertEqual(perf.increase(current, metrics), 0)
        self.assertAlmostEqual(perf.increase(dict(current, **{"显存峰值 MiB": 3080.55}), current), .1)
        with self.assertRaises(ValueError):
            perf.parse("valley", HEADER + line + "PASS_VISIT=true", "")
        with self.assertRaises(ValueError):
            perf.parse("game", HEADER + line, "")
        with self.assertRaises(ValueError):
            perf.parse("game", HEADER + line.replace("gpu=10", "gpu=0") + "PASS_VISIT=true", "")

    def test_daily_reference_and_isolation(self):
        self.run_fixture(1, [9, 10, 11], True)
        self.run_fixture(2, [11])
        self.run_fixture(3, [13])
        self.run_fixture(4, [20], env=ENV + ["other"])
        self.run_fixture(5, [20], case="ai")
        self.run_fixture(6, [21]*3, True)
        self.run_fixture(7, [22])
        rows = perf.history(self.root)
        self.assertEqual(rows[0]["values"]["frame"], 10)
        self.assertEqual(rows[1]["reference"], "1")
        self.assertEqual(rows[1]["last_good"], "1")
        self.assertEqual(rows[1]["commits"], [])
        self.assertNotIn("retest", rows[2])
        self.assertEqual(rows[2]["values"]["frame"], 13)
        self.assertNotIn("reference", rows[3])
        self.assertNotIn("reference", rows[4])
        self.assertEqual(rows[6]["reference"], "6")

    def test_fixed_step_and_memory(self):
        ai = "TIME owner_ms=1.23 step_ms=3.2 p95_ms=4.2\n"
        _, values = perf.parse("ai", HEADER + ai * 4, "")
        self.assertEqual(list(values.values()), [1.23, 3.2, 4.2])
        with self.assertRaises(ValueError):
            perf.parse("ai", HEADER + ai * 3, "")
        world = "WORLD build_ms=400 first_ms=900 memory_mb=210 growth_mb=-3.2\nPASS_VISIT=true"
        _, values = perf.parse("world", HEADER + world, "")
        self.assertEqual(values["内存变化 MiB"], -3.2)

    def test_gpu_route_requires_each_view_and_timing(self):
        log = HEADER.replace("1920, 1080", "3840, 2160") + "".join(
            f"GPU_ROUTE {site} frames=120 mean=12 p95=15 water=1.3 depth=2.5 opaque=3\n"
            for site in ("spawn", "edge", "dense")) + "PASS_GPU_ROUTE=true\n"
        _, metrics = perf.parse("gpu", log, "")
        self.assertEqual(len(metrics), 15)
        self.assertEqual(metrics["林缘 深度预通道"], 2.5)
        self.assertEqual(metrics["密林 水体"], 1.3)
        for before, after in [("3840", "1920"), ("dense", "edge"), ("120", "119"),
                              ("water=1.3", "water=0"), ("depth=2.5", ""), ("true", "false")]:
            with self.subTest(before=before), self.assertRaises(ValueError):
                perf.parse("gpu", log.replace(before, after, 1), "")

    def test_full_check_retests_and_keeps_the_baseline(self):
        self.run_fixture(1, [10]*3, True)
        for number, times, ok in [(2, [11]*3, True), (3, [13]*3 + [10]*3, True),
                                  (4, [13]*3 + [12]*3, False)]:
            folder = self.root / perf.HISTORY / str(number)
            folder.mkdir(parents=True)
            with patch.object(perf, "capture", side_effect=[(ENV, {"frame": t}) for t in times]) as capture:
                self.assertEqual(perf.record("game", folder, {"commit": "a"*40}, False, check=True, full=True), ok)
                self.assertEqual(capture.call_count, len(times))
            row = perf.history(self.root)[-1]
            self.assertEqual(row["reference"], "1")
            self.assertEqual("check_failure" in row, not ok)
        self.assertIn("frame", row["check_failure"])
        self.assertEqual(row["values"]["frame"], 12)
        self.assertEqual(row["initial"][0]["frame"], 13)
        self.assertEqual(len(list((self.root / perf.BASELINES).glob("*/*.result.json"))), 1)

    def test_gpu_baseline_rejects_mid_run_edits(self):
        folder = self.root / perf.HISTORY / "1"
        folder.mkdir(parents=True)
        with patch.object(perf, "gpu_inputs", side_effect=[{"shader": 1}, {"shader": 2}]), \
                patch.object(perf, "capture", return_value=(ENV, {"frame": 10})) as capture:
            self.assertFalse(perf.record("gpu", folder, {}, True))
        self.assertEqual(capture.call_count, 1)
        self.assertIn("shader", perf.history(self.root)[0]["error"])
        self.assertFalse((self.root / perf.BASELINES).exists())

    def test_faster_total_does_not_hide_a_pass_regression(self):
        base = {"林缘 GPU 均值": 16, "林缘 深度预通道": 3.5}
        changed = {"林缘 GPU 均值": 15, "林缘 深度预通道": 4.2}
        with patch.object(perf, "gpu_inputs", return_value={}), \
                patch.object(perf, "capture", side_effect=[(ENV, base)]*3 + [(ENV, changed)]*6):
            for index in (1, 2):
                folder = self.root / perf.HISTORY / str(index)
                folder.mkdir(parents=True)
                passed = perf.record("gpu", folder, {"commit": "a"*40}, index == 1, check=index == 2, full=index == 2)
                self.assertEqual(passed, index == 1)
        failure = perf.history(self.root)[-1]["check_failure"]
        self.assertIn("林缘 深度预通道", failure)
        self.assertNotIn("GPU 均值", failure)

    def test_full_check_tightens_only_confirmed_metrics(self):
        def run(index, first, second=None, baseline=False):
            folder = self.root / perf.HISTORY / str(index)
            folder.mkdir(parents=True)
            runs = [(ENV, first)] * 3
            if second:
                runs += [(ENV, second)] * 3
            with patch.object(perf, "capture", side_effect=runs) as capture:
                ok = perf.record("game", folder, {"commit": "a"*40}, baseline, check=not baseline, full=not baseline)
                self.assertEqual(capture.call_count, len(runs))
            return ok, perf.history(self.root)[-1]

        old = {"frame": 100, "depth": 100, "other": 100}
        _, base = run(1, old, baseline=True)
        self.assertTrue(run(2, dict(old, frame=95))[0])
        ok, row = run(3, dict(old, frame=89, depth=90), dict(old, frame=91, depth=97, other=105))
        self.assertTrue(ok)
        self.assertEqual(row["tightened"], {"frame": 91})
        self.assertEqual(perf.active_limits(base)[1], dict(old, frame=91))
        ok, row = run(4, dict(old, frame=102, depth=85), dict(old, frame=102, depth=85))
        self.assertFalse(ok)
        self.assertEqual(row["limits"]["frame"], 91)
        self.assertNotIn("tightened", row)
        self.assertEqual(perf.active_limits(base)[1], dict(old, frame=91))
        self.assertEqual(perf.history(self.root)[0]["values"], old)

    def test_same_hardware_different_computer(self):
        with patch.object(perf, "machine_key", return_value="first"):
            self.run_fixture(1, [10]*3, True)
        with patch.object(perf, "machine_key", return_value="second"):
            folder = self.root / perf.HISTORY / "2"
            folder.mkdir(parents=True)
            with patch.object(perf, "capture", return_value=(ENV, {"frame": 10})):
                self.assertFalse(perf.record("game", folder, {}, False, check=True))
            self.run_fixture(3, [20]*3, True)
        with patch.object(perf, "machine_key", return_value="first"):
            self.run_fixture(4, [10])
        self.assertEqual(perf.history(self.root)[-1]["reference"], "1")

    def test_affected_cases(self):
        for path, cases in [
                ("docs/performance/README.md", ()), ("scripts/ai/actor_lod.gd", ("ai",)),
                ("scripts/pcg/croft_guard.gd", ("ai",)), ("scripts/environment/crest_host.gd", ("water", "buoyancy")),
                ("assets/shaders/environment/crest_fields.glsl", ("water", "buoyancy")),
                ("scripts/pcg/forest_hlod.gd", ("valley", "gpu")),
                ("scripts/gen/world.gd", ("game", "world")), ("project.godot", perf.CASES),
                ("docs/performance/baselines/1/ai.result.json", perf.CASES)]:
            self.assertEqual(perf.affected_cases([path]), cases, path)
        self.assertEqual(perf.affected_cases(["scripts/ai/test.gd", "scripts/render/a.gd"]), ("valley", "ai", "gpu"))

    def test_cache_tracks_runtime_engine_and_reference_but_ignores_docs(self):
        exe = self.root / "godot.exe"
        exe.write_bytes(b"test")
        with patch.object(perf.godot_process, "game_executable", return_value=str(exe)), \
                patch.object(perf, "git") as git:
            git.return_value = "blob 1\tscripts/ai/a.gd\0"
            key = perf.cache_key("tree")
            self.assertTrue(key)
            git.return_value += "blob 2\tdocs/notes.md\0"
            self.assertEqual(perf.cache_key("tree"), key)
            git.return_value += "blob 3\tdocs/performance/baselines/1/ai.result.json\0"
            self.assertNotEqual(perf.cache_key("tree"), key)
            git.return_value = "blob 4\tscripts/ai/a.gd\0"
            self.assertNotEqual(perf.cache_key("tree"), key)
            git.return_value = "blob 1\tscripts/ai/a.gd\0"
            exe.write_bytes(b"rebuilt")
            self.assertNotEqual(perf.cache_key("tree"), key)

    def test_auto_reuses_only_matching_successful_checks(self):
        self.run_fixture(1, [10]*3, True, case="ai")
        with patch("sys.argv", ["performance.py", "auto", "--commit-check"]), \
                patch.object(perf, "git", return_value="scripts/ai/a.gd"), \
                patch.object(perf, "staged_tree", return_value="tree"), \
                patch.object(perf, "cache_key", return_value="first") as key, \
                patch.object(perf, "capture", return_value=(ENV, {"frame": 9})) as capture:
            self.assertEqual(perf.main(), 0)
            self.assertEqual(capture.call_count, 1)
            self.assertFalse((self.root / perf.LIMITS).exists())
            self.assertEqual(perf.main(), 0)
            self.assertEqual(capture.call_count, 1)
            key.return_value = "second"
            capture.return_value = (ENV, {"frame": 12})
            self.assertEqual(perf.main(), 1)
            self.assertEqual(perf.main(), 1)
            self.assertEqual(capture.call_count, 3)

    def test_daily_check_uses_first_result_without_retest_or_tightening(self):
        self.run_fixture(1, [10]*3, True)
        for value, expected in [(9, 0), (11, 0), (12, 1)]:
            with self.subTest(value=value), patch("sys.argv", ["performance.py", "game", "--check"]), \
                    patch.object(perf, "git", return_value="dirty"), \
                    patch.object(perf, "capture", return_value=(ENV, {"frame": value})) as capture:
                self.assertEqual(perf.main(), expected)
                self.assertEqual(capture.call_count, 1)
                row = perf.history(self.root)[-1]
                self.assertNotIn("retest", row)
                self.assertEqual("check_failure" in row, bool(expected))
                self.assertFalse((self.root / perf.LIMITS).exists())

    def test_only_release_check_repeats_when_all_cases_selected(self):
        with patch.object(perf, "git", return_value="project.godot"), \
                patch.object(perf, "staged_tree", return_value="tree"), \
                patch.object(perf, "cache_key", return_value="same"), \
                patch.object(perf, "gpu_inputs", return_value={}), \
                patch.object(perf, "capture", return_value=(ENV, {"frame": 10})) as capture:
            for args, count in [(["all", "--baseline"], 3), (["all"], 1), (["all", "--check"], 1),
                                (["auto", "--commit-check"], 1), (["all", "--commit-check"], 3)]:
                capture.reset_mock()
                with self.subTest(args=args), patch("sys.argv", ["performance.py", *args]):
                    self.assertEqual(perf.main(), 0)
                    self.assertEqual([(c.args[0], c.args[2]) for c in capture.call_args_list],
                                     [(case, i + 1) for case in perf.CASES for i in range(count)])

    def test_commit_runs_every_case_and_only_tightens_after_full_success(self):
        self.assertEqual(set(perf.CASES), {"game", "valley", "shore", "world", "water", "buoyancy", "ai", "gpu"})
        for succeeds in (False, True):
            calls = []

            def run(case, folder, meta, baseline, check, pending, *, full):
                self.assertTrue(full)
                self.assertTrue(check)
                self.assertFalse(baseline)
                self.assertEqual(meta["tree"], "tree")
                calls.append(case)
                if case == "game":
                    pending.append(({"case": case}, "limits"))
                return succeeds or case != "shore"

            with patch("sys.argv", ["performance.py", "all", "--commit-check"]), \
                    patch.object(perf, "git", return_value="head"), \
                    patch.object(perf, "cache_key", return_value="key"), \
                    patch.object(perf, "staged_tree", return_value="tree"), \
                    patch.object(perf, "record", side_effect=run), patch.object(perf, "save_limits") as save:
                self.assertEqual(perf.main(), int(not succeeds))
                self.assertEqual(calls, list(perf.CASES))
                self.assertEqual(save.call_count, int(succeeds))

    def test_staged_check_rejects_worktree_only_inputs(self):
        for outputs in [("tools/profile_ai_lod.gd", ""), ("", "assets/extra.tres")]:
            with patch.object(perf, "git", side_effect=outputs), self.assertRaises(SystemExit):
                perf.staged_tree()

    def test_check_rejects_unmatched_hardware_and_partial_retest(self):
        self.run_fixture(1, [10]*3, True)
        for number, runs in [(2, [(ENV + ["other"], {"frame": 10})]*3),
                             (3, [(ENV, {"frame": 14})]*3 + [(ENV, {"other": 1})]*3)]:
            folder = self.root / perf.HISTORY / str(number)
            folder.mkdir(parents=True)
            with patch.object(perf, "capture", side_effect=runs):
                self.assertFalse(perf.record("game", folder, {}, False, check=True, full=True))
        self.assertIn("No matching baseline", perf.history(self.root)[1]["check_failure"])
        self.assertIn("metrics changed", perf.history(self.root)[2]["error"])

    def test_water_reports(self):
        report = self.root / "sample.json"
        data = dict(resolution=[1920, 1080], samples=list(range(1, 121)), p50=61, p95=115)
        report.write_text(json.dumps(data))
        with patch.object(perf, "WATER", self.root):
            _, values = perf.parse("water", HEADER, "sample")
            self.assertEqual(values["GPU P99"], 119)
            row = {"one": {"forces_us": {"p50": 1250}, "total_ms": {"mean": 3}}}
            data["results"] = dict.fromkeys(["1", "16", "64"], row)
            report.write_text(json.dumps(data))
            _, values = perf.parse("buoyancy", HEADER, "sample")
            self.assertEqual(values["64 物体 CPU P50"], 1.25)

    def test_failure_and_board(self):
        folder = self.root / perf.HISTORY / "1"
        folder.mkdir(parents=True)
        with patch.object(perf, "capture", side_effect=ValueError("missing GPU")):
            self.assertFalse(perf.record("game", folder, {}, True))
        self.run_fixture(2, [1])
        (folder / "partial.pending").write_text("{")
        with server(self.root) as http:
            worker = threading.Thread(target=http.serve_forever)
            worker.start()
            try:
                url = f"http://127.0.0.1:{http.server_port}"
                with urlopen(url + "/api/performance") as response:
                    rows = json.load(response)
                self.assertEqual(rows[0]["error"], "missing GPU")
                self.assertNotIn("reference", rows[1])
                with urlopen(url + "/performance.js") as response:
                    self.assertIn(b"perfOpen", response.read())
            finally:
                http.shutdown()
                worker.join()
