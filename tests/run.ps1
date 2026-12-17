param([string]$Luau = 'luau')

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$source = [IO.File]::ReadAllText((Join-Path $root 'AquaAnimon.luau'))
$builder = New-Object Text.StringBuilder
[void]$builder.AppendLine('local source=[======[' + $source + ']======]')
foreach ($file in (Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.spec.luau' | Sort-Object Name)) {
    $spec = [IO.File]::ReadAllText($file.FullName)
    [void]$builder.AppendLine('do')
    [void]$builder.AppendLine('local test=assert(loadstring([======[' + $spec + ']======]))()')
    [void]$builder.AppendLine('local result=test(source)')
    [void]$builder.AppendLine('print("' + $file.Name + '", "passed:", result.passed)')
    [void]$builder.AppendLine('end')
}
[void]$builder.AppendLine('local wrapped,err=loadstring("return function(STATE) "..source.." end")')
[void]$builder.AppendLine('assert(wrapped,err) print("Wrapped controller compile: passed")')
$tempRoot = Join-Path $env:LOCALAPPDATA 'Temp\opencode'
if (-not (Test-Path -LiteralPath $tempRoot)) {
    [void](New-Item -ItemType Directory -Path $tempRoot)
}
$runner = Join-Path $tempRoot ('AquaAnimon-tests-' + [Guid]::NewGuid().ToString('N') + '.luau')
try {
    [IO.File]::WriteAllText($runner, $builder.ToString(), (New-Object Text.UTF8Encoding($false)))
    & $Luau $runner
    if ($LASTEXITCODE -ne 0) { throw "Luau tests failed with exit code $LASTEXITCODE" }
} finally {
    if (Test-Path -LiteralPath $runner) { Remove-Item -LiteralPath $runner }
}
