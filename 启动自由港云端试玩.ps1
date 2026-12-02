param(
    [ValidateSet('test_a', 'test_b')]
    [string]$Role,
    [string]$Godot = 'D:/Godot/Godot_v4.7.2-stable_win64_console.exe',
    [string]$ProfilePath = (Join-Path $PSScriptRoot '.local/raiderz_conversion/d1/play-private'),
    [switch]$CheckConnection
)

$project = Join-Path $PSScriptRoot '.local/raiderz_conversion/a1_map'
$launcher = Join-Path $PSScriptRoot 'tools/a1_freeport/run_cloud_playable.py'
if (-not (Test-Path -LiteralPath (Join-Path $ProfilePath 'roles.json'))) {
    throw '此机器尚未配置云端试玩凭证。'
}
$launcherArgs = @('-X', 'utf8', $launcher, $Godot, $project, $ProfilePath)
if ($Role) {
    $launcherArgs += @('--role', $Role)
}
if ($CheckConnection) {
    $launcherArgs += '--connect-check'
}
& python @launcherArgs
exit $LASTEXITCODE
