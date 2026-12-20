"""Bound Windows Godot output and the lifetime of its console wrapper and engine."""
from contextlib import ExitStack
import os
from pathlib import Path
import shutil
import subprocess
import time
import uuid

OUTPUT_LIMIT = 4 * 1024 * 1024


def game_executable():
    override = os.environ.get("GODOT", "").strip()
    if override:
        return override
    if os.name == "nt":
        root = Path(__file__).resolve().parent.parent
        exe = root / "engine/.build/godot-4.7.2-stable/bin/godot.windows.editor.x86_64.player.mono.console.exe"
        if exe.is_file():
            return str(exe)
        raise SystemExit("SlimeCage3D is required. Run ./engine/build.ps1 first.")
    return shutil.which("godot") or shutil.which("godot4")


def run(command, cwd, timeout, *, hidden_desktop=False):
    # Headless Godot already uses Dummy. Give GPU checks the same silent output.
    if hidden_desktop:
        options = command[:command.index("--")] if "--" in command else command
        if "--audio-driver" not in options:
            command = [command[0], "--audio-driver", "Dummy", *command[1:]]
    # Only the verification child inherits this flag. Editor runs keep normal input.
    env = dict(os.environ, SLIME_AUTOMATION="1")
    if os.name != "nt":
        return subprocess.run(command, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              timeout=timeout, env=env)

    import msvcrt
    try:
        import win32con
        import win32event
        import win32file
        import win32job
        import win32pipe
        import win32process
        import win32service
    except ImportError:
        raise SystemExit("Windows Godot checks require pywin32. Install with python -m pip install pywin32")

    with ExitStack() as stack:
        startup = win32process.STARTUPINFO()
        if hidden_desktop:
            startup.lpDesktop = "SlimeCapture_" + uuid.uuid4().hex
            desktop = win32service.CreateDesktop(startup.lpDesktop, 0, win32con.GENERIC_ALL, None)
            stack.callback(desktop.CloseDesktop)

        # The runner owns the only job handle. Even forced runner shutdown closes it.
        job = win32job.CreateJobObject(None, "")
        stack.callback(job.Close)
        info_class = win32job.JobObjectExtendedLimitInformation
        info = win32job.QueryInformationJobObject(job, info_class)
        info["BasicLimitInformation"]["LimitFlags"] |= win32job.JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        win32job.SetInformationJobObject(job, info_class, info)

        reader, writer = win32pipe.CreatePipe(None, 65536)
        stack.callback(reader.Close)
        stack.callback(writer.Close)
        stdin = stack.enter_context(open(os.devnull, "rb"))
        startup.dwFlags = win32con.STARTF_USESTDHANDLES
        startup.hStdInput = msvcrt.get_osfhandle(stdin.fileno())
        startup.hStdOutput = startup.hStdError = writer
        os.set_inheritable(stdin.fileno(), True)
        os.set_handle_inheritable(int(writer), True)
        process, thread, _, _ = win32process.CreateProcess(
            None, subprocess.list2cmdline(command), None, None, True,
            win32con.CREATE_NO_WINDOW | win32con.CREATE_SUSPENDED, env, str(cwd), startup)
        stack.callback(process.Close)
        stack.callback(thread.Close)
        try:
            # Assign before the console executable can spawn the engine.
            win32job.AssignProcessToJobObject(job, process)
        except BaseException:
            win32process.TerminateProcess(process, 1)
            raise
        win32process.ResumeThread(thread)

        output = bytearray()
        deadline = time.monotonic() + timeout
        exited = False
        # Keep our writer open until cleanup, so peeking an empty pipe is safe.
        while time.monotonic() < deadline:
            _, available, _ = win32pipe.PeekNamedPipe(reader, 0)
            if available:
                _, chunk = win32file.ReadFile(reader, min(available, OUTPUT_LIMIT + 1 - len(output)))
                output.extend(chunk)
                if len(output) > OUTPUT_LIMIT:
                    return subprocess.CompletedProcess(command, 1, bytes(output[:4096]) +
                                                       b"\nGodot output limit exceeded\n")
            elif exited:
                return subprocess.CompletedProcess(command, win32process.GetExitCodeProcess(process),
                                                   bytes(output))
            else:
                exited = win32event.WaitForSingleObject(process, 25) == win32event.WAIT_OBJECT_0
        raise subprocess.TimeoutExpired(command, timeout, output=bytes(output[:4096]))
