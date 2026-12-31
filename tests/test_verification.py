import ast
import contextlib
import io
import json
import subprocess
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import run

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import doc_drift
import generate_entries
import verify_slime


class JourneyTests(unittest.TestCase):
    def setUp(self):
        folder = self.enterContext(tempfile.TemporaryDirectory(dir=run.ROOT / "temp"))
        self.folder = Path(folder)
        self.enterContext(patch.object(verify_slime, "EVIDENCE_ROOT", self.folder / "records"))
        self.enterContext(patch.object(verify_slime, "readiness", return_value=(sys.executable, [])))

    def invoke(self, *args):
        with contextlib.redirect_stdout(io.StringIO()) as output:
            status = verify_slime.main([*args, "--json"])
        return status, json.loads(output.getvalue())

    def test_discovery_drift_and_plan_never_launch(self):
        mapping = verify_slime.load_map()
        rows = verify_slime.index.inventory(mapping)
        self.assertEqual(verify_slime.index.audit(mapping, rows), [])
        local = mapping["areas"]["life"]["local_checks"]
        without_local = [row for row in rows if Path(row["path"]).stem not in local]
        self.assertEqual(verify_slime.index.audit(mapping, without_local), [])
        with patch.object(run.godot_process, "run") as launch:
            for name in ("list", "audit", "inventory"):
                self.assertEqual(self.invoke(name)[0], 0)
            self.assertEqual(self.invoke("search", "跳跃")[0], 0)
            self.assertEqual(self.invoke("run", "missing")[0], 2)
            self.assertEqual(self.invoke("run", "build")[0], 2)
            self.assertIn("Ambiguous", self.invoke("run", "on")[1]["error"])
            self.assertIn("manual", self.invoke("run", "jump_feel")[1]["error"])
            status, plan = self.invoke("plan", "storage", "build_menu", "placement")
            self.assertEqual((status, len(plan["groups"])), (0, 2))
            self.assertEqual(len(self.invoke("plan", "movement", "--related")[1]["groups"]), 2)
            launch.assert_not_called()
        mapping["journeys"]["language"]["driver"] = "test_removed"
        rows.append(dict(path="tests/test_new.gd", command="test_new"))
        errors = verify_slime.index.audit(mapping, rows)
        self.assertIn("language", str(errors))
        self.assertIn("test_new", str(errors))
        self.assertEqual(self.invoke("audit")[0], 0)

    def test_missing_git_does_not_claim_untracked_files(self):
        with patch.object(subprocess, "check_output", side_effect=FileNotFoundError()):
            rows = verify_slime.index.inventory(verify_slime.load_map())
        self.assertTrue(rows)
        self.assertTrue(all(row["tracked"] is None for row in rows))

    def test_blocked_launch_records_remediation(self):
        with patch.object(verify_slime, "readiness", return_value=(None, [
                dict(ok=False, action="Build engine")])), patch.object(run.godot_process, "run") as launch:
            status, record = self.invoke("run", "movement")
        self.assertEqual(status, 1)
        self.assertEqual(record["problems"][0]["action"], "Build engine")
        launch.assert_not_called()

    def test_language_scratch_is_removed_on_timeout_and_retry(self):
        folders = []

        def execute(command, *_args):
            folder = Path(command[-1])
            self.assertEqual(folder.parent, run.ROOT / "temp")
            self.assertEqual(command[-2], "language-settings")
            self.assertFalse(any(folder.iterdir()))
            folders.append(folder)
            (folder / "language.cfg").write_bytes(b"temporary")
            if len(folders) == 1:
                raise subprocess.TimeoutExpired(command, 180, output=b"starting")
            return subprocess.CompletedProcess(command, 0, b"PASS_settings_roundtrip=true")

        with patch.object(run.godot_process, "run", side_effect=execute):
            self.assertFalse(run.run_one("mock", "language")[0])
            self.assertTrue(run.run_one("mock", "language")[0])
        self.assertNotEqual(*folders)
        self.assertFalse(any(folder.exists() for folder in folders))

    def test_failed_route_keeps_destination(self):
        ok, _, detail = run.assess(b"ERROR: Could not reach gate\nPASS_route=false\n", 0)
        self.assertFalse(ok)
        self.assertIn("Could not reach gate", detail)

    def run_output(self, output, *names):
        with patch.object(run.godot_process, "run", return_value=subprocess.CompletedProcess([], 0, output)) as launch:
            response = self.invoke("run", *names)
            launch.assert_called_once()
            return response

    def test_storage_failure_keeps_placement_observations(self):
        placement = b"PASS_menu=true\nPASS_valid_preview=true\nPASS_enter_does_not_place=true\nPASS_left_click_places=true\nPASS_cancel_hides_hint=true\n"
        status, record = self.run_output(placement + b"PASS_open_storage=true\nPASS_separate_storage=false\nPASS_take_back=true\nPASS_close_storage=true\n", "build_menu", "storage")
        self.assertEqual(status, 1)
        self.assertIn("separate_storage", record["detail"])
        self.assertTrue(record["observations"]["build_menu"]["observed"])
        self.assertFalse(record["observations"]["storage"]["observed"])
        placement = placement.replace(b"PASS_menu", b"PASS_preview_menu")
        self.assertEqual(self.run_output(placement, "placement")[0], 0)
        self.assertEqual(self.run_output(placement.replace(b"=true", b"=unknown"), "placement")[0], 1)

    def test_timeout_and_retry_preserve_raw_evidence(self):
        sentinel = self.folder / "unrelated.cfg"
        sentinel.write_bytes(b"keep")
        timeout = subprocess.TimeoutExpired([], 180, output=b"waiting for menu")
        with patch.object(run.godot_process, "run", side_effect=timeout):
            self.assertEqual(run.run_one("mock", "movement"), (False, "", "timeout waiting for menu"))
            status, failed = self.invoke("run", "movement")
        self.assertEqual(status, 1)
        self.assertIn("timeout", failed["detail"])
        status, success = self.run_output(b"PASS_NATIVE_ECS=true\n", "native_ecs")
        self.assertEqual(status, 0)
        self.assertNotEqual(success["run_id"], failed["run_id"])
        self.assertEqual(Path(failed["stdout"]).read_bytes(), timeout.output)
        for record in (failed, success):
            self.assertEqual(json.loads((Path(record["evidence_dir"]) / "manifest.json").read_text()), record)
        self.assertEqual(sentinel.read_bytes(), b"keep")

    def test_measurements_and_comparison(self):
        output = b"PASS_move=true\nPASS_cruise=true\nPASS_charge_squeezes=true\nPASS_hold_stays_down=true\nPASS_charge_stays_above_floor=true\nPASS_tap_jump=true\nPASS_charged_jump=true\n"
        self.assertEqual(self.run_output(output, "movement")[0], 1)
        files = []
        for rise in (b"0.754", b"0.760"):
            status, r = self.run_output(output + b"tap_rise=0.262 charged_rise=" + rise, "movement")
            self.assertEqual(status, 0)
            files.append(str(Path(r["evidence_dir"]) / "manifest.json"))
        self.assertEqual(self.invoke("compare", *files)[1]["delta_m"]["charged_rise"], 0.006)
        r["conditions"]["timing"] = []
        altered = self.folder / "changed.json"
        altered.write_text(json.dumps(r))
        self.assertNotEqual(self.invoke("compare", files[0], str(altered))[0], 0)

    def test_evidence_errors_are_nonzero(self):
        for method in ("write_bytes", "read_bytes"):
            with patch.object(Path, method, side_effect=OSError("broken output")):
                status, record = self.run_output(b"PASS_NATIVE_ECS=true\n", "native_ecs")
                self.assertEqual(status, 1)
                self.assertIn("broken output", record["detail"])
        path = self.folder / "file"
        path.touch()
        with patch.object(verify_slime, "EVIDENCE_ROOT", path), patch.object(run.godot_process, "run") as launch:
            status, record = self.invoke("run", "native_ecs")
            self.assertEqual(status, 1)
            self.assertIn("evidence_error", record)
            launch.assert_not_called()


class VerificationTests(unittest.TestCase):
    def test_blocked_driver_and_engine_are_read_only(self):
        with patch.object(run, "godot_bin", return_value="missing-engine.exe"), \
                patch.object(run.godot_process, "run") as launch, patch.object(Path, "mkdir") as write:
            _, checks = verify_slime.readiness({"bad": {"driver": "test_removed"}})
            self.assertTrue({"godot", "driver:bad"} <= {c["name"] for c in checks if not c["ok"] and c["action"]})
            launch.assert_not_called()
            write.assert_not_called()

    def test_batch_preserves_failure_and_following_success(self):
        output = (b"PASS_first=false\r\r\nSLIME_CASE test_a 0 30\r\r\n"
                  b"SLIME_CASE test_b 1 20\n"
                  b"SCRIPT ERROR: fixture\nSLIME_CASE test_c 0 42\n"
                  b"PASS_last=true\nSLIME_CASE test_d 0 12\n")
        with patch.object(run.godot_process, "run", return_value=subprocess.CompletedProcess([], 0, output)):
            results = run.run_batch("mock", ["a", "test_b", "c", "d"])
        self.assertEqual([result[0] for result, _ in results], [False, False, False, True])
        self.assertEqual(results[-1], ((True, "PASS_last=true", ""), 0.012))

    def test_batch_missing_result_recovers_remaining_case(self):
        for code in (0, 1):
            log = io.StringIO()
            with patch.object(sys, "argv", ["run.py", "a", "b", "c"]), \
                    patch.object(run, "batch_kind", return_value="default"), \
                    patch.object(run, "godot_bin", return_value="mock"), \
                    patch.object(run.godot_process, "run", return_value=subprocess.CompletedProcess(
                        [], code, b"SLIME_CASE test_a 0 50\n")), \
                    patch.object(run, "run_one", return_value=(True, "", "")) as single, \
                    contextlib.redirect_stdout(log):
                self.assertEqual(run.main(), 1)
            single.assert_called_once_with("mock", "c", ())
            self.assertIn("FAIL b", log.getvalue())
            self.assertIn("SUMMARY 2/3", log.getvalue())

    def test_batch_rejects_incomplete_or_invalid_protocol(self):
        for code, output in [(0, b"SLIME_CASE test_b 0 1\n"),
                             (1, b"SLIME_CASE test_a 0 1\nSLIME_CASE test_b 0 1\n"),
                             (0, b"SLIME_CASE test_a 0 1\nSLIME_CASE test_b 0 1\nSHADER ERROR: broken\n")]:
            with patch.object(run.godot_process, "run", return_value=subprocess.CompletedProcess([], code, output)):
                self.assertFalse(run.run_batch("mock", ["a", "b"])[-1][0][0])

    @unittest.skipUnless(sys.platform == "win32", "Windows verification batches")
    def test_batch_selection_preserves_named_order_and_isolation(self):
        names = ["form_data", "test_lab_stone", "world_load", "valley_play", "playground_folding", "presets"]
        self.assertEqual(list(run.groups(names, False)), [names[:2], *[[n] for n in names[2:]]])
        self.assertEqual(list(run.groups(names, True))[0], names[:2] + ["presets"])

    @unittest.skipUnless(sys.platform == "win32", "Windows verification batches")
    def test_fixed_clock_never_leaks_to_realtime_audio(self):
        names = ["bounce", "movement", "phase_one_stone_visual", "impact_audio", "water_entry", "form_data"]
        self.assertEqual(list(run.groups(names, False)),
                         [names[:3], ["impact_audio"], ["water_entry"], ["form_data"]])
        self.assertEqual(run.timing_args("test_impact_audio"), [])
        self.assertEqual(run.timing_args("test_movement"), ["--fixed-fps", "60"])

    def test_fixed_clock_standalone_scenes_keep_process_isolation(self):
        for name in run.FIXED_STANDALONE:
            with self.subTest(name=name):
                self.assertTrue((run.TESTS / f"test_{name}.gd").is_file())
                self.assertEqual(run.batch_kind(name), "standalone")
                self.assertEqual(run.timing_args("test_" + name), ["--fixed-fps", "60"])
        for name in ("buoyancy", "chapel", "depths_encounters", "head_contact",
                     "islet", "phase_two_inventory", "weather_wind"):
            self.assertIn(name, run.FIXED_STANDALONE)

    def test_wall_clock_checks_keep_default_timing(self):
        for name in ("body_audio", "shore_rest", "xpbd_player", "activity_runtime", "activity_stream"):
            self.assertEqual(run.timing_args("test_" + name), [], name)

    def test_full_schedule_keeps_every_case_and_bounds_batches(self):
        names = sorted(path.stem for path in run.TESTS.glob("test_*.gd"))
        batches = list(run.groups(names, True))
        self.assertEqual(sorted(name for batch in batches for name in batch), names)
        for batch in batches:
            self.assertLessEqual(len(batch), run.BATCH_SIZE)
            self.assertEqual(len({run.batch_kind(name) for name in batch}), 1)
            self.assertEqual(len({tuple(run.timing_args(name)) for name in batch}), 1)

    @unittest.skipUnless(sys.platform == "win32", "Windows verification batches")
    def test_gameplay_probes_are_adjacent_only_in_full_schedule(self):
        names = ["ground_motion", "wildlife", "fire_form", "test_background_simulation",
                 "world_surface_play", "world_load", "action_audio", "language"]
        self.assertEqual(list(run.groups(names, False)), [names[:5], *[[n] for n in names[5:]]])
        full = list(run.groups(names, True))
        self.assertEqual(full[0], [names[i] for i in (1, 3, 4, 2, 0)])
        self.assertEqual(run.timing_args("test_wildlife"), ["--fixed-fps", "60"])
        self.assertEqual(run.timing_args("test_action_audio"), [])

    def test_mesh_allocation_errors_fail_even_with_zero_exit(self):
        for error in (b"ERROR: Initializing already initialized RID",
                      b"ERROR: Attempting to initialize the wrong RID",
                      b"ERROR: Attempting to use an uninitialized RID",
                      b'ERROR: Parameter "mem" is null.\n   at: RID_Alloc<struct RendererDummy::DummyMesh,0>'):
            ok, _, detail = run.assess(error + b"\nPASS_result=true\n", 0)
            self.assertFalse(ok)
            self.assertIn("RID", detail)

    def test_invalid_instance_buffer_fails_even_with_zero_exit(self):
        output = b"ERROR: Cannot set a buffer on a Multimesh that is a different size\nPASS_survey=true\n"
        ok, _, detail = run.assess(output, 0)
        self.assertFalse(ok)
        self.assertIn("Multimesh", detail)

    def test_gameplay_setup_cost_does_not_hide_individual_results(self):
        output = (b"PLAY_SETUP 1 ms=1500 reused_cells=0\r\r\n"
                  b"SLIME_CASE test_wildlife 0 1800\n"
                  b"PASS_survey=false\nPLAY_TIME ticks=5 active_us=480000 free_us=120000\r\r\n"
                  b"SLIME_CASE test_world_surface_play 1 300\nPLAY_SETUP 2 ms=1100 reused_cells=49\n"
                  b"PLAY_TIME ticks=20 active_us=250000 free_us=100000\nSLIME_CASE test_ground_motion 0 1450\n")
        log = io.StringIO()
        with patch.object(run.godot_process, "run", return_value=subprocess.CompletedProcess([], 0, output)), \
                contextlib.redirect_stdout(log):
            results = run.run_batch("mock", ["wildlife", "world_surface_play", "ground_motion"])
        self.assertEqual([result[0] for result, _ in results], [True, False, True])
        self.assertIn("2 scene builds in 2.60s, 49 vegetation cells reused", log.getvalue())
        self.assertIn("first 1.50s, subsequent average 1.10s", log.getvalue())
        self.assertIn("25 physics ticks in 0.73s, teardown 0.22s", log.getvalue())

    def test_gameplay_cache_is_private_and_removed_on_timeout(self):
        folders = []

        def execute(command, *_args, **_kwargs):
            folder = Path(next(arg.split("=", 1)[1] for arg in command if arg.startswith("--play-cache=")))
            self.assertEqual(folder.parent, run.ROOT / "temp")
            self.assertFalse(any(folder.iterdir()))
            (folder / "recipe").write_bytes(b"fixture")
            folders.append(folder)
            if len(folders) == 2:
                raise subprocess.TimeoutExpired(command, 180)
            return subprocess.CompletedProcess(command, 0, (
                b"PLAY_SETUP 2 ms=100 reused_cells=49\nPLAY_CACHE island=true city=true solids=true "
                b"villages=3 houses=13 instances=98 survey=true forest=true actors=true rings=true\r\r\n"
                b"PLAY_CACHE housing=4\r\r\n"
                b"SLIME_CASE test_ground_motion 0 150\nSLIME_CASE test_fire_form 0 120\n"))

        log = io.StringIO()
        with patch.object(run.godot_process, "run", side_effect=execute), contextlib.redirect_stdout(log):
            for _ in range(2):
                run.run_batch("mock", ["ground_motion", "fire_form"])
                self.assertFalse(folders[-1].exists())
        self.assertNotEqual(*folders)
        self.assertIn("island=1 city=1", log.getvalue())
        self.assertIn("villages=3 houses=13 instances=98 housing=4", log.getvalue())
        self.assertIn("survey=1 forest=1 actors=1 rings=1", log.getvalue())

    def test_cache_writes_only_when_another_fixture_can_reuse_them(self):
        for cases in (["wildlife", "world_surface_play"], ["test_action_motion", "guard_contact"],
                      ["outpost", "guard_contact", "mill_foraging"],
                      ["action_motion", "outpost", "guard_contact", "mill_foraging"],
                      ["mill_foraging", "mill_neighbors", "mill_croft"], *run.SCENE_ROUTES,
                      ["test_settlement_life", "valley_crafts", "homestead"]):
            with patch.object(run.godot_process, "run", return_value=subprocess.CompletedProcess([], 0, b"")) as execute:
                run.run_batch("mock", cases)
            cached = any(arg.startswith("--play-cache=") for arg in execute.call_args.args[0])
            self.assertEqual(cached, bool(set(cases) & {"form_station", "meadow_hunt", "companion_outing"}))

    @unittest.skipUnless(sys.platform == "win32", "Windows verification batches")
    def test_hunt_route_is_ordered_only_in_full_schedule(self):
        names = ["guard_contact", "fire_form", "test_action_motion", "wildlife", "mill_foraging",
                 "mill_croft", "outpost", "mill_neighbors"]
        self.assertEqual(list(run.groups(names, False)), [names])
        self.assertEqual(list(run.groups(names, True)), [
            ["wildlife", "test_action_motion", "outpost", "guard_contact", "mill_foraging",
             "mill_neighbors", "mill_croft", "fire_form"]])

    @unittest.skipUnless(sys.platform == "win32", "Windows verification batches")
    def test_settlement_route_fits_after_probes_and_hunt(self):
        route = ["settlement_life", "test_valley_crafts", "homestead"]
        before = sorted(run.DEN_PROBES) + list(run.HUNT_ROUTE)
        names = ["fire_form", *reversed(route), *before]
        self.assertEqual(list(run.groups(names, False))[0][:4], names[:4])
        self.assertEqual(list(run.groups(names, True))[0], before + route)
        for case in route:
            self.assertEqual(run.timing_args(case), ["--fixed-fps", "60"])

    @unittest.skipUnless(sys.platform == "win32", "Windows verification batches")
    def test_full_gameplay_routes_stay_in_one_batch_each(self):
        names = sorted("test_" + name for name in run.GAMEPLAY_CASES)
        batches = list(run.groups(names, True))
        for route in run.SCENE_ROUTES:
            steps = ["test_" + name for name in route]
            batch = next(group for group in batches if steps[0] in group)
            start = batch.index(steps[0])
            self.assertEqual(batch[start:start + len(steps)], steps)
            for step in steps:
                self.assertEqual(run.timing_args(step), ["--fixed-fps", "60"])
        self.assertFalse(run.GAMEPLAY_CASES & run.FIXED_STANDALONE)

    def test_driver_handoffs_match_cache_decisions(self):
        driver = (run.TESTS / "batch_runner.gd").read_text(encoding="utf-8")
        mapping = driver.split("const NEXT_STOP := ", 1)[1].split("}", 1)[0] + "}"
        links = {(source.removeprefix("test_"), target.removeprefix("test_"))
                 for source, targets in ast.literal_eval(mapping).items() for target in targets}
        self.assertEqual(links, run.SCENE_LINKS)

    @unittest.skipUnless(sys.platform == "win32", "Windows verification batches")
    def test_named_batch_moves_boundary_before_a_route(self):
        prefix = ["fire_form"] * (run.BATCH_SIZE - 1)
        route = ["test_meadow_animals", "nursery_ride", "test_nursery_wake", "nursery_mat"]
        self.assertEqual(list(run.groups(prefix + route, False)), [prefix, route])

    def test_rid_failure_is_attributed_to_its_own_case(self):
        output = (b"SLIME_CASE test_driftwood 0 1100\nERROR: Initializing already initialized RID\n"
                  b"SLIME_CASE test_mainland_dragon 0 140\n")
        with patch.object(run.godot_process, "run", return_value=subprocess.CompletedProcess([], 0, output)):
            results = run.run_batch("mock", ["driftwood", "mainland_dragon"])
        self.assertEqual([result[0] for result, _ in results], [True, False])

    def test_shared_routes_require_adjacent_forward_steps(self):
        for cases in (["mill_croft", "mill_neighbors"], ["mill_foraging", "mill_croft"],
                      ["mill_neighbors", "mill_neighbors"], ["homestead", "valley_crafts"],
                      ["settlement_life", "homestead"], ["valley_crafts", "valley_crafts"],
                      ["mill_croft", "settlement_life"], ["tunnel_side", "tunnel_camera"],
                      ["fire_damage", "oil_digestion"], ["water_combat", "chia_gel"]):
            with patch.object(run.godot_process, "run", return_value=subprocess.CompletedProcess([], 0, b"")) as execute:
                run.run_batch("mock", cases)
            self.assertTrue(any(arg.startswith("--play-cache=") for arg in execute.call_args.args[0]))

    def test_batch_timeout_keeps_completed_results(self):
        timeout = subprocess.TimeoutExpired([], 180, output=b"SLIME_CASE test_a 0 4\nwaiting")
        with patch.object(run.godot_process, "run", side_effect=timeout):
            results = run.run_batch("mock", ["a", "b", "c"])
        self.assertEqual(len(results), 2)
        self.assertTrue(results[0][0][0])
        self.assertFalse(results[1][0][0])
        self.assertIn("timeout", results[1][0][2])

    @unittest.skipUnless(sys.platform == "win32", "Windows verification batches")
    def test_only_completion_renews_timeout(self):
        script = ("import time; time.sleep(.7); print('SLIME_CASE test_a 0 700', flush=True); "
                  "time.sleep(.7); print('ordinary output', flush=True); time.sleep(5)")
        with self.assertRaises(subprocess.TimeoutExpired) as caught:
            run.godot_process.run([sys.executable, "-c", script], run.ROOT, 1.2, progress=run.CASE_END.search)
        self.assertIn(b"ordinary output", caught.exception.output)

    def test_assertion_with_zero_exit_still_fails(self):
        result = subprocess.CompletedProcess([], 0, b"PASS_water=false\n")
        with patch.object(run.godot_process, "run", return_value=result):
            self.assertFalse(run.run_one("mock", "water")[0])

    @unittest.skipUnless(sys.platform == "win32", "Windows console logger")
    def test_synchronous_log_drain_preserves_order_and_tail(self):
        # The Windows logger blocks in FlushFileBuffers on every line. A 25 ms
        # polling reader spends over six seconds here even on an idle machine.
        launcher = """
import ctypes, msvcrt, os
handle = ctypes.c_void_p(msvcrt.get_osfhandle(1))
for i in range(256):
    os.write(1 + i % 2, bytes([i]))
    if not ctypes.windll.kernel32.FlushFileBuffers(handle):
        raise ctypes.WinError()
os.write(2, b'!' * 65536)
os.write(1, b'end')
"""
        expected = bytes(range(256)) + b"!" * 65536 + b"end"
        with patch.object(run.godot_process, "OUTPUT_LIMIT", len(expected)):
            result = run.godot_process.run([sys.executable, "-c", launcher], run.ROOT, 4)
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout, expected)

    @unittest.skipUnless(sys.platform == "win32", "Windows process tree")
    def test_output_limit_stops_noisy_process(self):
        with patch.object(run.godot_process, "OUTPUT_LIMIT", 8192):
            result = run.godot_process.run(
                [sys.executable, "-c", "print('x' * 65536)"], run.ROOT, 5)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b"output limit exceeded", result.stdout)
        self.assertLess(len(result.stdout), 8192)

    @unittest.skipUnless(sys.platform == "win32", "Windows process tree")
    def test_timeout_stops_descendant(self):
        import win32api
        import win32con
        import win32event

        launcher = (
            "import subprocess, sys; "
            "child = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(15)']); "
            "print(child.pid, flush=True); child.wait()"
        )
        with self.assertRaises(subprocess.TimeoutExpired) as caught:
            run.godot_process.run([sys.executable, "-c", launcher], run.ROOT, 2)
        pid = int(caught.exception.output.strip())
        try:
            process = win32api.OpenProcess(win32con.SYNCHRONIZE, False, pid)
        except win32api.error as error:
            self.assertEqual(error.winerror, 87)  # PID already gone.
        else:
            try:
                self.assertEqual(win32event.WaitForSingleObject(process, 2000), win32event.WAIT_OBJECT_0)
            finally:
                process.Close()

    def test_stale_scene_check_never_writes(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(generate_entries, "ROOT", Path(tmp)):
            root = Path(tmp)
            (root / "data").mkdir()
            (root / "scenes").mkdir()
            (root / "test.gd").touch()
            entry = {"script": "test.gd", "root": "Root"}
            (root / "data/entries.json").write_text(json.dumps({"pcg_test": entry, "play_test": entry}))
            generate_entries.generate()
            generate_entries.generate(check=True)
            entry["root"] = "Changed"
            (root / "data/entries.json").write_text(json.dumps({"pcg_test": entry, "play_test": entry}))
            with self.assertRaisesRegex(ValueError, "stale scene"):
                generate_entries.generate(check=True)
            self.assertNotIn("Changed", (root / "scenes/play_test.tscn").read_text())

    def test_unowned_runtime_script_fails_drift(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(doc_drift, "ROOT", Path(tmp)):
            root = Path(tmp)
            (root / "scripts").mkdir()
            (root / "docs/modules").mkdir(parents=True)
            (root / "scripts/a.gd").touch()
            (root / "docs/modules/a.md").write_text("---\nowner_files:\n  - scripts/a.gd\n---\n")
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(doc_drift.main(), 0)
                (root / "scripts/b.gd").touch()
                self.assertEqual(doc_drift.main(), 1)

    def test_folding_failure_propagates(self):
        calls = []

        def run_case(_exe, _name, args):
            calls.append(args[-1])
            return args[-1] != "crawl", "", "fixture"

        with patch.object(sys, "argv", ["run.py", "playground_folding"]), \
                patch.object(run, "godot_bin", return_value="mock"), \
                patch.object(run, "run_one", side_effect=run_case), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(run.main(), 1)
        self.assertEqual(calls, ["idle", "jump", "crawl", "move_crawl"])

    def test_python_failure_stops_full_run(self):
        with patch.object(sys, "argv", ["run.py"]), patch.object(run.subprocess, "run") as command:
            command.side_effect = lambda args, **kwargs: subprocess.CompletedProcess(args, int("unittest" in args))
            self.assertEqual(run.main(), 1)
            self.assertIn("unittest", command.call_args.args[0])

    def test_localization_failure_stops_quick_and_full_runs(self):
        for args in (["run.py", "--quick"], ["run.py"]):
            with self.subTest(args=args), patch.object(sys, "argv", args), patch.object(run.subprocess, "run") as command:
                command.return_value = subprocess.CompletedProcess([], 1)
                self.assertEqual(run.main(), 1)
                command.assert_called_once()
                self.assertIn("tools/check_localization.py", command.call_args.args[0])


if __name__ == "__main__":
    unittest.main()
