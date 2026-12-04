param(
    [Parameter(Mandatory = $true)]
    [string]$GodotConsole
)

$ErrorActionPreference = 'Stop'
$godotPath = (Resolve-Path -LiteralPath $GodotConsole).Path
$template = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../prototypes/09_strategy')).Path
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('vahren-tide-portable-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($scratch) | Out-Null
$scratch = (Resolve-Path -LiteralPath $scratch).Path
$sender = Join-Path $scratch 'sender-game'
$receiver = Join-Path $scratch 'receiver-game'
$logs = Join-Path $scratch 'logs'
$omitted = Join-Path $scratch 'omitted-source-assets'
[IO.Directory]::CreateDirectory($logs) | Out-Null
[IO.Directory]::CreateDirectory($omitted) | Out-Null

# 明示した作業場所の中だけを移す。元のリポジトリはコピー元として読む。
function Move-ScratchItem([string]$Path, [string]$Destination) {
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $dest = [IO.Path]::GetFullPath($Destination)
    $prefix = $scratch + [IO.Path]::DirectorySeparatorChar
    if (-not $resolved.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -or
        -not $dest.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -or
        (Test-Path -LiteralPath $dest)) {
        throw "試験用の場所へ移せません。 $Path"
    }
    Move-Item -LiteralPath $resolved -Destination $dest
}

function Invoke-TideGodot([string]$Project, [string]$Label, [string[]]$Arguments) {
    $profile = Join-Path $scratch ('vahren-tide-f5-profile-' + $Label)
    [IO.Directory]::CreateDirectory($profile) | Out-Null
    $before = @($env:APPDATA, $env:LOCALAPPDATA, $env:VAHREN_TIDE_F5_PROFILE)
    try {
        $env:APPDATA = $profile
        $env:LOCALAPPDATA = $profile
        $env:VAHREN_TIDE_F5_PROFILE = $profile
        $tideLog = Join-Path $logs ($Label + '.log')
        $tideErrors = Join-Path $logs ($Label + '.stderr.log')
        $commandLine = ((@('--headless', '--path', $Project) + $Arguments) | ForEach-Object {
            if ($_ -match '\s') { '"' + $_ + '"' } else { $_ }
        }) -join ' '
        $process = Start-Process -FilePath $godotPath -ArgumentList $commandLine -WindowStyle Hidden -Wait -PassThru `
            -RedirectStandardOutput $tideLog -RedirectStandardError $tideErrors
        if ($process.ExitCode -ne 0) {
            Get-Content -LiteralPath $tideLog -Tail 30
            Get-Content -LiteralPath $tideErrors -Tail 15
            throw "$Label の検査に失敗しました。 $tideLog"
        }
        Write-Output $Label
        Get-Content -LiteralPath $tideLog -Encoding UTF8 | Select-String '成功|門破壊|：F5|本体内の攻城地図'
    }
    finally {
        $env:APPDATA = $before[0]
        $env:LOCALAPPDATA = $before[1]
        $env:VAHREN_TIDE_F5_PROFILE = $before[2]
    }
}

foreach ($project in @($sender, $receiver)) {
    [IO.Directory]::CreateDirectory($project) | Out-Null
    Get-ChildItem -LiteralPath $template -Force |
        Where-Object { $_.Name -ne '.godot' } |
        Copy-Item -Destination $project -Recurse -Force
}

$campaignAssets = @(
    'data/maps/field_reeds_w.json',
    'data/maps/field_flat_e.json',
    'data/maps/siege_tide_keep.json',
    'data/strategy/returning_tide_campaign.json',
    'data/strategy/assets/returning_tide_chart.png',
    'data/strategy/assets/returning_tide_keep_before.png',
    'data/strategy/assets/returning_tide_keep_rise.png'
)
foreach ($asset in $campaignAssets) {
    $target = Join-Path $receiver $asset
    Move-ScratchItem $target (Join-Path $omitted (Split-Path -Leaf $target))
    $import = $target + '.import'
    if (Test-Path -LiteralPath $import) {
        Move-ScratchItem $import (Join-Path $omitted (Split-Path -Leaf $import))
    }
}

$testScript = 'res://tests/check_returning_tide_portable_f5.gd'
Invoke-TideGodot $sender 'import-sender' @('--import')
foreach ($side in @('west', 'east')) {
    $case = Join-Path $scratch $side
    [IO.Directory]::CreateDirectory($case) | Out-Null
    Invoke-TideGodot $sender ('send-' + $side) @('--script', $testScript, '--', 'send', $case, $side)
    Move-ScratchItem (Join-Path $case 'original-work') (Join-Path $case 'moved-work')
    Move-ScratchItem (Join-Path $scratch ('vahren-tide-f5-profile-send-' + $side)) (Join-Path $scratch ('retired-profile-' + $side))
}
Move-ScratchItem $sender (Join-Path $scratch 'retired-sender-game')

Invoke-TideGodot $receiver 'import-receiver' @('--import')
foreach ($side in @('west', 'east')) {
    $case = Join-Path $scratch $side
    Invoke-TideGodot $receiver ('receive-' + $side) @('--script', $testScript, '--', 'receive', $case, $side)
}

Write-Output "試験用のゲーム、移設作品、保存枠と記録 $scratch"
