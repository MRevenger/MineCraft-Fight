# Rebuild the local Toy port from the selected production snapshot.
$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '../..')
try {
    New-Item -ItemType Directory -Force -Path logs,distribution/toy/site/toy/fight | Out-Null
    $editor = if ($env:TOY_GODOT) { $env:TOY_GODOT } else { (Resolve-Path 'distribution/toy/engine/Godot_v4.6.2-stable_win64_console.exe').Path }
    $repo = if (Test-Path 'distribution/source/.git') { 'distribution/source' } else { '.' }
    $archive = Join-Path $PWD 'distribution/toy/release.zip'
    git -C $repo archive HEAD -o $archive -- game art config.json project.godot
    if ($LASTEXITCODE) { throw 'Snapshot failed' }
    python tools/toy/prepare-web.py
    if ($LASTEXITCODE) { throw 'Staging failed' }
    python tools/toy/subset-font.py
    if ($LASTEXITCODE) { throw 'Font subset failed' }
    & $editor --path distribution/toy/project --headless --import 2>&1 | Tee-Object logs/toy-import.log
    if ($LASTEXITCODE) { throw 'Import failed' }
    & $editor --path distribution/toy/project --headless --export-release Toy 2>&1 | Tee-Object logs/toy-export.log
    if ($LASTEXITCODE) { throw 'Export failed' }
    python tools/toy/pack-toy.py
    if ($LASTEXITCODE) { throw 'ZIP validation failed' }
    if (Test-Path 'tools/toy/check-toy.py') {
        python -X utf8 tools/toy/check-toy.py desktop narrow wide phone landscape sandbox restricted webkit 2>&1 | Tee-Object logs/toy-check.log
        if ($LASTEXITCODE) { throw 'Browser validation failed' }
    }
} finally {
    Pop-Location
}