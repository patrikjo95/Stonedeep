# Checks Stonedeep's Lua before you load the game.
# Run from the Stonedeep folder:  powershell -File tools\check.ps1
#   1. LuaJIT (Lua 5.1, same as WoW) compiles each file: catches syntax errors.
#   2. luacheck: undefined/misspelled names, unused variables.
#   3. Lua language server + WoW API definitions: wrong API names and argument types.

$ErrorActionPreference = 'Continue'
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
$failed = $false

Write-Host '== Syntax (LuaJIT / Lua 5.1)'
foreach ($f in Get-ChildItem -Filter *.lua) {
    & luajit -bl $f.FullName > $null
    if ($LASTEXITCODE -ne 0) { $failed = $true } else { Write-Host "  ok  $($f.Name)" }
}

Write-Host '== luacheck'
& luacheck . --codes --no-color
if ($LASTEXITCODE -ne 0) { $failed = $true }

Write-Host '== Lua language server (WoW API)'
$json = Join-Path $env:TEMP 'stonedeep-luals-check.json'
if (Test-Path $json) { Remove-Item $json }
& lua-language-server --check . --checklevel=Warning --check_out_path=$json > $null 2>&1
$raw = if (Test-Path $json) { (Get-Content $json -Raw).Trim() } else { '' }
if ($raw -and $raw -ne '[]' -and $raw -ne '{}') {
    $r = $raw | ConvertFrom-Json
    foreach ($p in $r.PSObject.Properties) {
        $file = Split-Path ([uri]::UnescapeDataString($p.Name)) -Leaf
        foreach ($d in $p.Value) {
            Write-Host ("  {0}:{1} [{2}] {3}" -f $file, ($d.range.start.line + 1), $d.code, ($d.message -replace "`n", ' '))
            $failed = $true
        }
    }
} else {
    Write-Host '  no problems'
}

if ($failed) { Write-Host 'CHECK FAILED'; exit 1 } else { Write-Host 'ALL CHECKS PASSED' }
