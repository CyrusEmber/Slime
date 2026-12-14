"""Run a Godot capture on a non-interactive Windows desktop."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[1]


def render(command):
    if os.name != "nt":
        return subprocess.call(command, cwd=ROOT)

    import msvcrt
    try:
        import win32con
        import win32event
        import win32process
        import win32service
    except ImportError:
        sys.exit("Windows captures require pywin32. Install with python -m pip install pywin32")

    # Never switch the interactive desktop or fall back to launching there.
    name = "SlimeCapture_" + uuid.uuid4().hex
    desktop = win32service.CreateDesktop(name, 0, win32con.GENERIC_ALL, None)
    try:
        startup = win32process.STARTUPINFO()
        startup.lpDesktop = name
        startup.dwFlags = win32con.STARTF_USESTDHANDLES
        with open(os.devnull, "rb") as stdin, tempfile.TemporaryFile() as log:
            startup.hStdInput = msvcrt.get_osfhandle(stdin.fileno())
            startup.hStdOutput = startup.hStdError = msvcrt.get_osfhandle(log.fileno())
            for stream in (stdin, log):
                os.set_inheritable(stream.fileno(), True)
            process, thread, _, _ = win32process.CreateProcess(
                None, subprocess.list2cmdline(command), None, None, True,
                win32con.CREATE_NO_WINDOW, None, str(ROOT), startup)
            thread.Close()
            try:
                win32event.WaitForSingleObject(process, win32event.INFINITE)
                log.seek(0)
                shutil.copyfileobj(log, sys.stdout.buffer)
                return win32process.GetExitCodeProcess(process)
            finally:
                process.Close()
    finally:
        desktop.CloseDesktop()


if __name__ == "__main__":
    godot = os.getenv("GODOT") or shutil.which("godot") or shutil.which("godot4")
    if not godot:
        sys.exit("Set GODOT to the Godot executable.")
    if "--script" not in sys.argv[1:]:
        sys.exit("Usage: python tools/capture.py --script res://tools/shoot.gd -- label hero")
    sys.exit(render([godot, "--path", str(ROOT), *sys.argv[1:]]))
