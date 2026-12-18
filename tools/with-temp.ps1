param([Parameter(Mandatory)][scriptblock]$Task)

$ErrorActionPreference = 'Stop'
$root = Join-Path (Split-Path -Parent $PSScriptRoot) 'temp'
if ((Get-Item -LiteralPath $root -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw "Refusing redirected temp directory $root"
}
$previous = $env:TEMP, $env:TMP, $env:TMPDIR
$folder = New-Item -ItemType Directory -Path $root -Name ([guid]::NewGuid().ToString('N'))
$path = $folder.FullName
try {
    $env:TEMP = $env:TMP = $env:TMPDIR = $path
    & $Task $path
} finally {
    $env:TEMP, $env:TMP, $env:TMPDIR = $previous
    if (Test-Path -LiteralPath $path) {
        $target = Get-Item -LiteralPath $path -Force
        if ($target.Parent.FullName -ne $root -or
            ($target.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            ((Get-Item -LiteralPath $root -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Unsafe cleanup path $path"
        }
        Remove-Item -LiteralPath $target.FullName -Recurse -Force
    }
}
