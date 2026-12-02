param(
    [switch]$Female,
    [switch]$Test,
    [switch]$Capture
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$engine = 'D:/Godot/Godot_v4.7.2-stable_win64_console.exe'
$assetRoot = Join-Path $root '.local/raiderz_conversion/a2_character'
$project = Join-Path $assetRoot 'bow_190540_combat'
$files = @{
    'rig_probe.json' = Join-Path $assetRoot 'bow_male/rig_probe.json'
    'rig_female.json' = Join-Path $assetRoot 'bow_female/rig_probe.json'
    'rig_view.gd' = Join-Path $PSScriptRoot 'ani_probe.gd'
    'main.gd' = Join-Path $PSScriptRoot 'bow_190540_combat.gd'
}
$timingFile = Join-Path $assetRoot 'bow_male/bow_timing.json'
foreach ($source in @($files.Values) + @($engine, $timingFile)) {
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "Required local playtest file missing: $source"
    }
}

New-Item -ItemType Directory -Path $project -Force | Out-Null
foreach ($entry in $files.GetEnumerator()) {
    Copy-Item -LiteralPath $entry.Value -Destination (Join-Path $project $entry.Key)
}
$timing = Get-Content -LiteralPath $timingFile -Raw | ConvertFrom-Json
# Source: GameServer talent.xml and talent_ext.xml, skill 190540. Convert 2500 cm/s to 25 m/s.
$timing | Add-Member -NotePropertyName range -NotePropertyValue 15
$timing | Add-Member -NotePropertyName cooldown -NotePropertyValue 0.7
$timing | Add-Member -NotePropertyName stamina -NotePropertyValue 5
$timing | Add-Member -NotePropertyName projectile_speed -NotePropertyValue 25
$timing | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $project 'bow_timing.json') -Encoding ASCII

@'
config_version=5

[application]
config/name="Yuanlie - Bow Trial 190540"
run/main_scene="res://main.tscn"

[display]
window/size/viewport_width=1100
window/size/viewport_height=680
window/stretch/mode="canvas_items"

[rendering]
renderer/rendering_method="gl_compatibility"
environment/defaults/default_clear_color=Color(0.07, 0.10, 0.12, 1)
'@ | Set-Content -LiteralPath (Join-Path $project 'project.godot') -Encoding ASCII

@'
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://main.gd" id="1"]

[node name="BowTrial" type="Node3D"]
script = ExtResource("1")
'@ | Set-Content -LiteralPath (Join-Path $project 'main.tscn') -Encoding ASCII

$godotArguments = @('--path', $project)
if ($Test) { $godotArguments += @('--headless', '--quit-after', '300') }
$godotArguments += '--'
if ($Female) { $godotArguments += '--female' }
if ($Test) { $godotArguments += '--test' }
if ($Capture) { $godotArguments += '--capture' }
& $engine @godotArguments
exit $LASTEXITCODE
