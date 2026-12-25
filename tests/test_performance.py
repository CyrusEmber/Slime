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
        with self.assertRaises(ValueError):
            perf.parse("valley", HEADER + line + "PASS_VISIT=true", "")
        with self.assertRaises(ValueError):
            perf.parse("game", HEADER + line, "")
        with self.assertRaises(ValueError):
            perf.parse("game", HEADER + line.replace("gpu=10", "gpu=0") + "PASS_VISIT=true", "")

    def test_reference_retest_and_isolation(self):
        self.run_fixture(1, [9, 10, 11], True)
        self.run_fixture(2, [10, 11, 40])
        self.run_fixture(3, [12, 13, 12, 11, 10, 10])
        self.run_fixture(4, [20]*3, env=ENV + ["other"])
        self.run_fixture(5, [20]*3, case="ai")
        self.run_fixture(6, [21]*3, True)
        self.run_fixture(7, [22]*3)
        rows = perf.history(self.root)
        self.assertEqual(rows[1]["reference"], "1")
        self.assertEqual(rows[1]["last_good"], "1")
        self.assertEqual(rows[1]["commits"], [])
        self.assertEqual(rows[2]["initial"][0]["frame"], 12)
        self.assertEqual(rows[2]["values"]["frame"], 10)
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
        self.run_fixture(2, [1]*3)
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
