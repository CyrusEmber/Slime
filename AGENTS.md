# Running Slime on Windows

Use `./run-slime.ps1` to launch the project with its default Godot executable at
`D:\Godot\Godot_v4.7.2-stable_mono_win64.exe`. Pass `-Playground` to open the
playground directly.

For headless checks, use the matching
`D:\Godot\Godot_v4.7.2-stable_mono_win64_console.exe` with `--path` pointing to
this repository. Run both launch modes through approved desktop execution in
Codex. The sandboxed Godot process reports missing .NET assemblies even though
the installed files are available during a desktop launch.
