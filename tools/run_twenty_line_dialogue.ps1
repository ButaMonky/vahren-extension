# 作者側で書き出し、まっさらな受取用プロフィールで通常タイトルを通す。
param(
    [Parameter(Mandatory = $true)][string]$GodotConsole,
    [Parameter(Mandatory = $true)][string]$Materials,
    [string]$Trial
)
$ErrorActionPreference = 'Stop'
$godot = (Resolve-Path -LiteralPath $GodotConsole).Path
$source = (Resolve-Path -LiteralPath $Materials).Path
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../prototypes/09_strategy')).Path
if (!$Trial) {
    $Trial = Join-Path ([IO.Path]::GetTempPath()) ('vahren-dialogue-20-' + [Guid]::NewGuid().ToString('N'))
}
$Trial = [IO.Path]::GetFullPath($Trial)
if (Test-Path -LiteralPath $Trial) { throw "新しい作業場所を指定してください。$Trial" }
[void][IO.Directory]::CreateDirectory($Trial)

function Move-Fixture([string]$Leaf, [string]$NewLeaf) {
    $old = (Resolve-Path -LiteralPath (Join-Path $Trial $Leaf)).Path
    $new = [IO.Path]::GetFullPath((Join-Path $Trial $NewLeaf))
    if ((Split-Path -Parent $old) -ne $Trial -or (Split-Path -Parent $new) -ne $Trial -or (Test-Path -LiteralPath $new)) {
        throw "試験用フォルダーの中でだけ移動できます。$old"
    }
    Move-Item -LiteralPath $old -Destination $new
}

function Invoke-Dialogue([string]$Phase, [string]$Script) {
    $profile = Join-Path $Trial ($Phase + '-profile')
    [void][IO.Directory]::CreateDirectory($profile)
    $env:APPDATA = $profile
    $env:LOCALAPPDATA = $profile
    $log = Join-Path $Trial ($Phase + '.log')
    $commandLine = @('--path', ('"' + $project + '"'), '--windowed', '--resolution', '1920x1080', '--script', ('res://tests/acceptance/' + $Script), '--quit-after', '1800')
    $process = Start-Process -FilePath $godot -ArgumentList $commandLine -RedirectStandardOutput $log -RedirectStandardError ($log + '.err') -Wait -PassThru
    $output = @(Get-Content -LiteralPath $log, ($log + '.err') -Encoding utf8)
    $summary = @($output | Select-String '成功\s*\d+、失敗\s*0')
    $bad = @($output | Select-String '(?i:^\s*(?:(?:SCRIPT |USER )?ERROR|FATAL)|\bleaked\b)|^NG[: ]|失敗\s*[1-9]')
    if ($process.ExitCode -ne 0 -or $summary.Count -ne 1 -or $bad.Count) {
        $output | Select-Object -Last 25 | Write-Host
        throw "$Phase の試験に失敗しました。ログ $log"
    }
    $summary.Line | Write-Output
}

$keys = @('APPDATA','LOCALAPPDATA','VAHREN_DIALOGUE_TRIAL','VAHREN_DIALOGUE_MATERIALS','VAHREN_DIALOGUE_AUTHOR_CAPTURE','VAHREN_DIALOGUE_RECEIVED','VAHREN_DIALOGUE_PLAY_CAPTURE')
$oldValues = @{}
foreach ($key in $keys) { $oldValues[$key] = [Environment]::GetEnvironmentVariable($key, 'Process') }
try {
    $env:VAHREN_DIALOGUE_TRIAL = $Trial
    $env:VAHREN_DIALOGUE_MATERIALS = $source
    $env:VAHREN_DIALOGUE_AUTHOR_CAPTURE = Join-Path $Trial 'author.png'
    Invoke-Dialogue 'sender' 'editor_twenty_line_dialogue_author.gd'
    Move-Fixture 'original-game' 'received-game'
    Move-Fixture 'author-input' 'retired-author-input'
    $env:VAHREN_DIALOGUE_RECEIVED = Join-Path $Trial 'received-game'
    $env:VAHREN_DIALOGUE_PLAY_CAPTURE = Join-Path $Trial 'play.png'
    Invoke-Dialogue 'receiver' 'editor_twenty_line_dialogue_play.gd'
    Write-Output $Trial
}
finally {
    foreach ($key in $keys) { [Environment]::SetEnvironmentVariable($key, $oldValues[$key], 'Process') }
}
