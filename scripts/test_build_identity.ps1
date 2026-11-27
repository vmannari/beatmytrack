[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'build_identity.ps1')
$fixtureRoot = Join-Path (Split-Path -Parent $PSScriptRoot) ('build/build-identity-fixture-' + [guid]::NewGuid().ToString('N'))
[System.IO.Directory]::CreateDirectory((Join-Path $fixtureRoot 'game/tests')) | Out-Null
$encoding = New-Object System.Text.UTF8Encoding($false)
foreach ($relative in $script:CheckpointLayoutDependencies) {
    $destination = Join-Path $fixtureRoot $relative
    [System.IO.Directory]::CreateDirectory((Split-Path -Parent $destination)) | Out-Null
    [System.IO.File]::WriteAllText($destination, "# fixture $relative", $encoding)
}
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/project.godot'), "[application]`nconfig/base_version=`"fixture`"`nconfig/version=`"old`"`n", $encoding)
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/export_presets.cfg'), "exclude_filter=`"tests/*`"`nversion/name=`"`"`n", $encoding)
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/car.gd'), "extends Node`n", $encoding)
& git -C $fixtureRoot init -q
if ($LASTEXITCODE) { throw 'Fixture Git initialization failed.' }
$first = Write-ClientBuildIdentity $fixtureRoot $fixtureRoot
$second = Write-ClientBuildIdentity $fixtureRoot $fixtureRoot
if ($first -cne $second) { throw 'Identical sources must keep the same build identity.' }
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/tests/diagnostic.gd'), '# excluded fixture', $encoding)
if ((Write-ClientBuildIdentity $fixtureRoot $fixtureRoot) -cne $first) { throw 'Export-excluded tests must not change client identity.' }
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/car.gd.uid'), 'uid://generated-metadata', $encoding)
if ((Write-ClientBuildIdentity $fixtureRoot $fixtureRoot) -cne $first) { throw 'Engine-generated UID metadata must not change the source identity.' }
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/car.gd'), "extends Node`nvar changed: bool = true`n", $encoding)
$dirty = Write-ClientBuildIdentity $fixtureRoot $fixtureRoot
if ($dirty -ceq $first) { throw 'Uncommitted runtime changes must change client identity.' }
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/new_asset.txt'), 'new shipped asset', $encoding)
$untracked = Write-ClientBuildIdentity $fixtureRoot $fixtureRoot
if ($untracked -ceq $dirty) { throw 'New shipping assets must change client identity.' }
$project = [System.IO.File]::ReadAllText((Join-Path $fixtureRoot 'game/project.godot'))
$identity = [System.IO.File]::ReadAllText((Join-Path $fixtureRoot 'game/core/build_identity.gd'))
if (-not $project.Contains('config/version="' + $untracked + '"') -or -not $identity.Contains('const ID: String = "' + $untracked + '"')) { throw 'Runtime and export versions must match.' }
function Get-PreviewHash {
    $text = [System.IO.File]::ReadAllText((Join-Path $fixtureRoot 'game/core/build_identity.gd'))
    $match = [regex]::Match($text, 'GARAGE_PREVIEW_SHA256: String = "([a-f0-9]{64})"')
    if (-not $match.Success) { throw 'Generated preview fingerprint is missing.' }
    return $match.Groups[1].Value
}
function Get-HeaderHash {
    $text = [System.IO.File]::ReadAllText((Join-Path $fixtureRoot 'game/core/build_identity.gd'))
    $match = [regex]::Match($text, 'HEADER_PREVIEW_SHA256: String = "([a-f0-9]{64})"')
    if (-not $match.Success) { throw 'Generated header fingerprint is missing.' }
    return $match.Groups[1].Value
}
function Get-AppearanceHash {
    $text = [System.IO.File]::ReadAllText((Join-Path $fixtureRoot 'game/core/build_identity.gd'))
    $match = [regex]::Match($text, 'HEADER_APPEARANCE_SHA256: String = "([a-f0-9]{64})"')
    if (-not $match.Success) { throw 'Generated appearance fingerprint is missing.' }
    return $match.Groups[1].Value
}
$headerBefore = Get-HeaderHash
[System.IO.Directory]::CreateDirectory((Join-Path $fixtureRoot 'game/backend')) | Out-Null
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/backend/transport.gd'), '# unrelated transport', $encoding)
$transportBuild = Write-ClientBuildIdentity $fixtureRoot $fixtureRoot
if ($transportBuild -ceq $untracked -or (Get-HeaderHash) -cne $headerBefore) { throw 'Transport edits must not invalidate header appearances.' }
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/core/app.gd'), '# unrelated navigation', $encoding)
Write-ClientBuildIdentity $fixtureRoot $fixtureRoot | Out-Null
if ((Get-HeaderHash) -cne $headerBefore) { throw 'App navigation edits must not invalidate header appearances.' }
$previewBefore = Get-PreviewHash
[System.IO.Directory]::CreateDirectory((Join-Path $fixtureRoot 'game/ui')) | Out-Null
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/ui/garage_page.gd'), '# changed label', $encoding)
$menuBuild = Write-ClientBuildIdentity $fixtureRoot $fixtureRoot
if ($menuBuild -ceq $transportBuild -or (Get-PreviewHash) -cne $previewBefore) { throw 'Menu changes must update the build while retaining saved preview pictures.' }
if ((Get-HeaderHash) -cne $headerBefore) { throw 'Garage page composition must not invalidate header appearances.' }
foreach ($relative in @('game/ui/own_profile_page.gd','game/ui/header_car_picker.gd','game/ui/garage_preloader.gd','game/localization/en.po','game/core/features/garage.gd')) {
    $destination = Join-Path $fixtureRoot $relative
    [System.IO.Directory]::CreateDirectory((Split-Path -Parent $destination)) | Out-Null
    [System.IO.File]::WriteAllText($destination, '# unrelated presentation', $encoding)
    Write-ClientBuildIdentity $fixtureRoot $fixtureRoot | Out-Null
    if ((Get-HeaderHash) -cne $headerBefore) { throw "Non-rendering source invalidated header pictures: $relative" }
    if (@(Get-GaragePreviewVehicles $relative).Count -ne 0) { throw "Non-rendering source invalidated carousel pictures: $relative" }
}
foreach ($relative in @('game/ui/header_icon_renderer.gd','game/ui/header_simple_cache.gd','game/ui/rivalry_simple_car.gd','game/ui/header_car_appearance_cache.gd','game/ui/rivalry_preview_finish.gdshader')) {
    $priorHeader = Get-HeaderHash
    [System.IO.File]::WriteAllText((Join-Path $fixtureRoot $relative), '# visual source or unknown dependency', $encoding)
    Write-ClientBuildIdentity $fixtureRoot $fixtureRoot | Out-Null
    if ((Get-HeaderHash) -ceq $priorHeader) { throw "Visual/unknown source must invalidate header pictures: $relative" }
}
[System.IO.Directory]::CreateDirectory((Join-Path $fixtureRoot 'game/vehicle')) | Out-Null
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/vehicle/compact_coachwork.gd'), '# first body', $encoding)
Write-ClientBuildIdentity $fixtureRoot $fixtureRoot | Out-Null
$bodyPreview = Get-PreviewHash
if ($bodyPreview -ceq $previewBefore) { throw 'A new model source must invalidate old pictures.' }
$headerBody = Get-HeaderHash
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/vehicle/compact_coachwork.gd'), '# revised body', $encoding)
Write-ClientBuildIdentity $fixtureRoot $fixtureRoot | Out-Null
$revisedPreview = Get-PreviewHash
if ($revisedPreview -ceq $bodyPreview) { throw 'A model edit must invalidate old pictures.' }
if ((Get-HeaderHash) -ceq $headerBody) { throw 'Model edits must invalidate header appearances.' }
[System.IO.Directory]::CreateDirectory((Join-Path $fixtureRoot 'game/assets/liveries')) | Out-Null
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/assets/liveries/stripe.svg'), '<svg/>', $encoding)
Write-ClientBuildIdentity $fixtureRoot $fixtureRoot | Out-Null
$liveryPreview = Get-PreviewHash
if ($liveryPreview -ceq $revisedPreview) { throw 'Livery artwork must invalidate old pictures.' }
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/ui/garage_reflections.gd'), '# revised reflections', $encoding)
Write-ClientBuildIdentity $fixtureRoot $fixtureRoot | Out-Null
if ((Get-PreviewHash) -ceq $liveryPreview) { throw 'Lighting/reflection changes must invalidate old pictures.' }
$renderPreview = Get-PreviewHash
$renderHeader = Get-HeaderHash
$project = [System.IO.File]::ReadAllText((Join-Path $fixtureRoot 'game/project.godot'))
[System.IO.File]::WriteAllText((Join-Path $fixtureRoot 'game/project.godot'), $project + "`n[rendering]`nrenderer/rendering_method=`"mobile`"`n", $encoding)
Write-ClientBuildIdentity $fixtureRoot $fixtureRoot | Out-Null
if ((Get-PreviewHash) -ceq $renderPreview) { throw 'Project rendering changes must invalidate old pictures.' }
if ((Get-HeaderHash) -ceq $renderHeader) { throw 'Rendering changes must invalidate header appearances.' }
$appearance = Get-AppearanceHash
foreach ($relative in @('game/editor/view_state.gd','game/race/race.gd','game/track/bridge_mesh_builder.gd','game/assets/audio/vehicles/engine.wav','game/vehicle/vehicle_audio.gd','game/ui/header_car_appearance_cache.gd')) {
    $destination = Join-Path $fixtureRoot $relative
    [System.IO.Directory]::CreateDirectory((Split-Path -Parent $destination)) | Out-Null
    [System.IO.File]::WriteAllText($destination, '# unrelated to icon pixels', $encoding)
}
Write-ClientBuildIdentity $fixtureRoot $fixtureRoot | Out-Null
if ((Get-AppearanceHash) -cne $appearance) { throw 'Editor, race, audio and cache scheduling changes must keep saved icons.' }
foreach ($relative in @('game/ui/header_icon_renderer.gd','game/track/ink.gdshader','game/vehicle/compact_coachwork.gd','game/assets/liveries/stripe.svg','godot-version.txt')) {
    $destination = Join-Path $fixtureRoot $relative
    [System.IO.File]::AppendAllText($destination, '# changed visual input', $encoding)
    Write-ClientBuildIdentity $fixtureRoot $fixtureRoot | Out-Null
    $nextAppearance = Get-AppearanceHash
    if ($nextAppearance -ceq $appearance) { throw "Rendering input must invalidate saved icons: $relative" }
    $appearance = $nextAppearance
}
Write-Host 'BUILD_IDENTITY: 39 checks passed; isolated fixture retained in build/.'
