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


def run(command, cwd, timeout, *, hidden_desktop=False, progress=None):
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

    from concurrent.futures import ThreadPoolExecutor
    import msvcrt
    import winerror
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

        stopped = win32event.CreateEvent(None, True, False, None)
        stack.callback(stopped.Close)
        reader, writer = win32pipe.CreatePipe(None, 65536)
        stack.callback(reader.Close)

        deadline = time.monotonic() + timeout

        def drain():
            nonlocal deadline
            # Godot calls FlushFileBuffers after printing. Polling the pipe stalls
            # the game for one polling interval per line, including during physics.
            output = bytearray()
            offset = 0
            try:
                while len(output) <= OUTPUT_LIMIT:
                    size = min(65536, OUTPUT_LIMIT + 1 - len(output))
                    _, chunk = win32file.ReadFile(reader, size)
                    output.extend(chunk)
                    if progress:
                        end = output.rfind(b"\n", offset)
                        if end >= offset:
                            if progress(bytes(output[offset:end + 1])):
                                deadline = time.monotonic() + timeout
                            offset = end + 1
            except win32file.error as error:
                if error.winerror != winerror.ERROR_BROKEN_PIPE:
                    raise
            finally:
                win32event.SetEvent(stopped)
            return output

        # Close the entire process tree and our copy of the writer before joining
        # the reader, including on timeout and exceptions. Drain the final bytes.
        pool = stack.enter_context(ThreadPoolExecutor(max_workers=1))
        writers = stack.enter_context(ExitStack())
        writers.callback(writer.Close)
        # The runner owns the only job handle. Even forced runner shutdown closes it.
        job = win32job.CreateJobObject(None, "")
        writers.callback(job.Close)
        info_class = win32job.JobObjectExtendedLimitInformation
        info = win32job.QueryInformationJobObject(job, info_class)
        info["BasicLimitInformation"]["LimitFlags"] |= win32job.JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        win32job.SetInformationJobObject(job, info_class, info)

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
            os.set_handle_inheritable(int(writer), False)
            # Assign before the console executable can spawn the engine.
            win32job.AssignProcessToJobObject(job, process)
        except BaseException:
            win32process.TerminateProcess(process, 1)
            raise
        output_task = pool.submit(drain)
        win32process.ResumeThread(thread)
        while True:
            remaining = deadline - time.monotonic()
            result = win32event.WaitForMultipleObjects(
                [process, stopped], False, max(0, int(remaining * 1000)))
            if result != win32event.WAIT_TIMEOUT or time.monotonic() >= deadline:
                break
        writers.close()
        output = output_task.result()
        if result == win32event.WAIT_TIMEOUT:
            raise subprocess.TimeoutExpired(command, timeout, output=bytes(output[:OUTPUT_LIMIT if progress else 4096]))
        if len(output) > OUTPUT_LIMIT:
            return subprocess.CompletedProcess(command, 1, bytes(output[:OUTPUT_LIMIT if progress else 4096]) +
                                               b"\nGodot output limit exceeded\n")
        return subprocess.CompletedProcess(command, win32process.GetExitCodeProcess(process),
                                           bytes(output))
