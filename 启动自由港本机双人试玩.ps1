param(
    [string]$Godot = 'D:/Godot/Godot_v4.7.2-stable_win64_console.exe'
)

$project = Join-Path $PSScriptRoot '.local/raiderz_conversion/a1_map'
$launcher = Join-Path $PSScriptRoot 'tools/a1_freeport/check_playable.py'
if (-not (Test-Path -LiteralPath (Join-Path $project 'c1_reward_config.json'))) {
    throw '缺少自由港样板数据。请先生成共用碰撞包和 C1 配置。'
}

& python -X utf8 $launcher $Godot $project --open
exit $LASTEXITCODE
