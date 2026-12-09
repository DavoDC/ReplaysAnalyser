<#
Builds Release|x64 and fails when the exe needs the VC++ redistributable.

The app ships as one exe, so the CRT is linked statically (/MT) and a clean
machine needs no VC++ redistributable. This check proves it: dumpbin
/dependents must list no VCRUNTIME*, MSVCP*, CONCRT* or api-ms-win-crt-* DLL.

Usage: powershell -ExecutionPolicy Bypass -File Scripts\check-no-redist.ps1
Exit 0 = no redist needed, 1 = redist DLL found, 2 = build or tool failure.
#>
$ErrorActionPreference = "Stop"
$start = Get-Date
$repo = Split-Path -Parent $PSScriptRoot
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$msbuild = & $vswhere -latest -products * -find "MSBuild\**\Bin\MSBuild.exe" | Select-Object -First 1
$dumpbin = & $vswhere -latest -products * -find "VC\Tools\MSVC\**\bin\Hostx64\x64\dumpbin.exe" | Select-Object -First 1
if (-not $msbuild -or -not $dumpbin) { Write-Host "FAIL: MSBuild or dumpbin not found"; exit 2 }

$sln = Join-Path $repo "Project\ReplaysAnalyser.sln"
& $msbuild $sln /p:Configuration=Release /p:Platform=x64 /m /nologo /v:minimal
if ($LASTEXITCODE -ne 0) { Write-Host "FAIL: build exited $LASTEXITCODE"; exit 2 }

$exe = Get-ChildItem -Path $repo -Recurse -Filter "ReplaysAnalyser.exe" |
    Where-Object { $_.FullName -match '\\x64\\Release\\' } |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $exe) { Write-Host "FAIL: Release x64 exe not found"; exit 2 }

$deps = & $dumpbin /nologo /dependents $exe.FullName | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '\.dll$' }
$redist = $deps | Where-Object { $_ -match '^(vcruntime|msvcp|concrt|api-ms-win-crt-)' }
Write-Host "exe: $($exe.FullName)"
Write-Host "dependents: $($deps -join ', ')"
Write-Host ("elapsed: {0:N1}s" -f ((Get-Date) - $start).TotalSeconds)
if ($redist) { Write-Host "FAIL: needs the VC++ redistributable: $($redist -join ', ')"; exit 1 }
Write-Host "PASS: no VC++ redistributable needed"
exit 0
