"""Run from tools/with-temp.ps1. Only the throwaway editor project enables the plugin."""

import concurrent.futures
from pathlib import Path
import shutil
import socket
import sys
import time

import godot_process


ROOT = Path(__file__).resolve().parents[1]
PROBE = '''@tool
extends "res://addons/world_activity/original.gd"


func _enter_tree() -> void:
	super._enter_tree()
	_run.call_deferred()


func _exit_tree() -> void:
	super._exit_tree()
	print("EDITOR_DETACHED")


func _until(text: String) -> bool:
	var limit := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < limit:
		if _inspector.panels.has(0) and text in _inspector.panels[0].info.text:
			return true
		await get_tree().process_frame
	push_error("Missing " + text + " in " + str(_inspector.panels[0].info.text))
	get_tree().quit(1)
	return false


func _run() -> void:
	for i in 12:
		await get_tree().process_frame
	var ready_file := FileAccess.open("res://editor.ready", FileAccess.WRITE)
	ready_file.close()
	var deadline := Time.get_ticks_msec() + 50000
	while not FileAccess.file_exists("res://game.ready"):
		if Time.get_ticks_msec() >= deadline:
			push_error("Game did not finish loading")
			get_tree().quit(1)
			return
		await get_tree().process_frame
	_inspector._send(0, "inspect")
	if not await _until("/root/Basement/Islet   v1"):
		return
	var panel: Dictionary = _inspector.panels[0]
	var session := _inspector.get_session(0)
	if not session.is_active() or not "Virtual" in panel.info.text:
		push_error("Missing active session metrics")
		get_tree().quit(1)
		return
	panel.input.text = JSON.stringify({"gravity": 0})
	_inspector._send(0, "preview")
	if not await _until("Invalid field"):
		return
	session.send_message("slime_activity:preview", [{"ambient_voices": -4}])
	if not await _until("Rejected"):
		return
	_inspector._send(0, "inspect")
	if not await _until("/root/Basement/Islet   v1"):
		return
	if panel.input.text != JSON.stringify({"gravity": 0}):
		push_error("Refresh overwrote an unsent edit")
		get_tree().quit(1)
		return
	var started := Time.get_ticks_usec()
	panel.input.text = JSON.stringify({"frame_usec": 991, "ambient_voices": 12})
	_inspector._send(0, "preview")
	if not await _until("/root/Basement/Islet   v2"):
		return
	print("EDITOR_PREVIEW_ROUNDTRIP_US ", Time.get_ticks_usec() - started)
	await get_tree().create_timer(0.2).timeout
	_inspector._send(0, "undo")
	if not await _until("/root/Basement/Islet   v3"):
		return
	if not await _until("/root/Gate/Islet   v1"):
		return
	panel.input.text = JSON.stringify({"frame_usec": 1060, "particle_limit": 3215})
	_inspector._send(0, "preview")
	if not await _until("/root/Gate/Islet   v2"):
		return
	await get_tree().create_timer(0.2).timeout
	# Leave the connection alive long enough to receive the undo sent by detach().
	get_tree().create_timer(2.0).timeout.connect(get_tree().quit.bind(0))
	EditorInterface.set_plugin_enabled.call_deferred("world_activity", false)
'''


def run(folder: Path):
    if not folder.is_dir() or folder.parent != ROOT / "temp" or any(folder.iterdir()):
        raise ValueError("Use a fresh tools/with-temp.ps1 directory")
    editor = folder / "editor"
    for name in ("scripts/activity/presets.gd", "scripts/activity/schedule.gd",
                 "addons/world_activity/plugin.cfg", "addons/world_activity/plugin.gd"):
        dest = editor / name
        dest.parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(ROOT / name, dest.with_name("original.gd") if dest.name == "plugin.gd" else dest)
    (editor / "addons/world_activity/plugin.gd").write_text(PROBE, encoding="utf8")
    # The engine starts --debug-server only with a nonempty game_path.
    # Open an unmodified copy of the existing scene. The editor only needs its
    # non-tool root type. The remote client loads the real game and its assets.
    (editor / "scenes").mkdir()
    shutil.copyfile(ROOT / "scenes/pcg_test.tscn", editor / "scenes/pcg_test.tscn")
    (editor / "scripts/gen").mkdir()
    (editor / "scripts/gen/islet.gd").write_text("extends Node3D\n", encoding="utf8")
    (editor / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="ActivityProbe"\n'
        'run/main_scene="res://scenes/pcg_test.tscn"\n[editor_plugins]\n'
        'enabled=PackedStringArray("res://addons/world_activity/plugin.cfg")\n', encoding="utf8")
    with socket.socket() as reservation:
        reservation.bind(("127.0.0.1", 0))
        uri = "tcp://127.0.0.1:" + str(reservation.getsockname()[1])
    base = [godot_process.game_executable(), "--headless", "--max-fps", "60"]
    command = base + ["--editor", "--path", str(editor), "--debug-server", uri, "--quit-after", "30000",
                      "--log-file", str(folder / "editor.log")]
    with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
        future = pool.submit(godot_process.run, command, editor, 95, hidden_desktop=True)
        until = time.monotonic() + 25
        while not (editor / "editor.ready").exists() and not future.done() and time.monotonic() < until:
            time.sleep(0.1)
        if not (editor / "editor.ready").exists():
            raise RuntimeError(future.result().stdout.decode("utf8", "replace")[-2200:])
        game = godot_process.run(base + ["--path", str(ROOT), "--remote-debug", uri,
                                "--log-file", str(folder / "game.log"), "--script",
                                "res://tools/activity_debug_client.gd", "--", str(editor / "game.ready")],
                                ROOT, 80, hidden_desktop=True)
        host = future.result()
    for result, marker in ((host, "EDITOR_DETACHED"), (game, "PASS_editor_session=true")):
        output = result.stdout.decode("utf8", "replace")
        print(output[-2500:])
        if result.returncode or "ERROR:" in output or "Unknown message: slime_activity" in output or marker not in output:
            raise RuntimeError((marker, result.returncode))


if __name__ == "__main__":
    run(Path(sys.argv[1]).resolve())
