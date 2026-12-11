[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$mcpDirectory = Join-Path $projectRoot '.godot/slime-mcp'
$checkout = Join-Path $mcpDirectory 'godot-mcp'
$serverDirectory = Join-Path $checkout 'server'
$entryPoint = Join-Path $serverDirectory 'dist/index.js'
$revision = '71f444f3c02a9cab0e22dcfcb625fbeeebe95c4a'
$httpPort = 7426

function Invoke-Checked {
    param([string]$Program, [string[]]$Arguments)

    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Program exited with code $LASTEXITCODE."
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $checkout '.git'))) {
    New-Item -Path $mcpDirectory -ItemType Directory -Force | Out-Null
    Invoke-Checked git @('clone', '--no-checkout', 'https://github.com/elfensky/godot-mcp.git', $checkout)
    Invoke-Checked git @('-C', $checkout, 'checkout', '--detach', $revision)
}

$installedRevision = Invoke-Checked git @('-C', $checkout, 'rev-parse', 'HEAD')
if ($installedRevision -ne $revision) {
    throw "Godot MCP checkout at $checkout is not at $revision."
}

if (-not (Test-Path -LiteralPath $entryPoint -PathType Leaf)) {
    Invoke-Checked npm.cmd @('--prefix', $serverDirectory, 'ci', '--ignore-scripts', '--no-audit', '--no-fund')
    Invoke-Checked npm.cmd @('--prefix', $serverDirectory, 'run', 'build')
}

$godotExecutable = @($env:GODOT_PATH,
    'D:/Godot/Godot_v4.7.2-stable_mono_win64_console.exe',
    'E:/Godot/Godot_v4.7.2-stable_mono_win64_console.exe') |
    Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } |
    Select-Object -First 1
if (-not $godotExecutable) {
    throw 'Could not find the Godot 4.7.2 Mono console executable. Set GODOT_PATH to its absolute path.'
}

$daemonFile = Join-Path $projectRoot '.godot/mcp-daemon.json'
$errorLog = Join-Path $mcpDirectory 'godot-mcp.stderr.log'
$listener = Get-NetTCPConnection -State Listen -LocalPort $httpPort -ErrorAction SilentlyContinue
if ($listener) {
    $existing = Get-Content -LiteralPath $daemonFile -Raw -ErrorAction SilentlyContinue | ConvertFrom-Json
    if ($existing.projectPath -eq $projectRoot -and $existing.httpPort -eq $httpPort -and
        $existing.pid -in $listener.OwningProcess) {
        Write-Output "Slime Godot MCP is running at http://127.0.0.1:$httpPort/mcp"
        return
    }
    throw "Port $httpPort is occupied. Could not verify a matching Slime Godot MCP daemon."
}

$node = (Get-Command node.exe -ErrorAction Stop).Source
$previousGodotPath = $env:GODOT_PATH
try {
    $env:GODOT_PATH = $godotExecutable
    $nodeArguments = @('"{0}"' -f $entryPoint) + @('--daemon', '--no-force', '--port', $httpPort,
        '--project', ('"{0}"' -f $projectRoot))
    $daemon = Start-Process -FilePath $node -ArgumentList $nodeArguments -WorkingDirectory $projectRoot `
        -RedirectStandardError $errorLog -WindowStyle Hidden -PassThru
} finally {
    $env:GODOT_PATH = $previousGodotPath
}

$deadline = (Get-Date).AddSeconds(12)
do {
    Start-Sleep -Milliseconds 250
    if (Test-Path -LiteralPath $daemonFile) {
        $started = Get-Content -LiteralPath $daemonFile -Raw | ConvertFrom-Json -ErrorAction SilentlyContinue
        if ($started.pid -eq $daemon.Id -and $started.httpPort -eq $httpPort) {
            $ports = Get-NetTCPConnection -OwningProcess $daemon.Id -State Listen -ErrorAction SilentlyContinue
            if ($httpPort -in $ports.LocalPort -and $started.wsPort -in $ports.LocalPort) {
                Write-Output "Slime Godot MCP started at http://127.0.0.1:$httpPort/mcp (PID $($daemon.Id))."
                return
            }
        }
    }
} until ($daemon.HasExited -or (Get-Date) -ge $deadline)
throw "Godot MCP did not start. See $errorLog."
