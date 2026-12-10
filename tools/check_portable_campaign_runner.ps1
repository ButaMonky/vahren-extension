param(
    [Parameter(Mandatory)]
    [ValidateSet('Send', 'Receive')]
    [string] $Mode,

    [ValidateSet('Campaign', 'RegisteredGame')]
    [string] $Check = 'Campaign'
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$release = 'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip'
$digest = '731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953'
$engine = Join-Path $env:RUNNER_TEMP 'godot-4.7.2'
$archiveName = if ($Check -eq 'RegisteredGame') { 'registered-game.zip' } else { 'tide-campaign.zip' }
$archive = Join-Path $env:RUNNER_TEMP $archiveName
$project = Join-Path $PSScriptRoot '../prototypes/09_strategy'
$importLog = Join-Path $env:RUNNER_TEMP 'resource-import.log'
$problem = '^(?:ERROR|SCRIPT ERROR|NG):|\bleaked\b'

Invoke-WebRequest -Uri $release -OutFile "$engine.zip"
if ((Get-FileHash -LiteralPath "$engine.zip" -Algorithm SHA256).Hash -ne $digest) {
    throw 'Godot のダウンロード内容が照合値と異なります。'
}
Expand-Archive -LiteralPath "$engine.zip" -DestinationPath $engine
$godot = Join-Path $engine 'Godot_v4.7.2-stable_win64_console.exe'
$env:APPDATA = Join-Path $env:RUNNER_TEMP 'vahren-test-profile'
& $godot --version
& $godot --headless --path $project --import *> $importLog
if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $importLog -Pattern $problem -CaseSensitive -Quiet)) {
    Get-Content -LiteralPath $importLog -Tail 60
    throw 'Godot の素材の取り込みに失敗しました。'
}

function Invoke-CampaignCheck([string] $Test, [string] $Pattern, [string[]] $TestArgs = @()) {
    $log = Join-Path $env:RUNNER_TEMP "$Test.log"
    & $godot --headless --path $project --script "res://tests/$Test.gd" @TestArgs *> $log
    $exitCode = $LASTEXITCODE
    Get-Content -LiteralPath $log
    if ($exitCode -ne 0 -or -not (Select-String -LiteralPath $log -Pattern $Pattern -Quiet) -or
        (Select-String -LiteralPath $log -Pattern $problem -CaseSensitive -Quiet)) {
        throw "配布試験 $Mode / $Test に失敗しました。"
    }
}

if ($Mode -eq 'Receive' -and (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $env:VAHREN_CAMPAIGN_SHA256) {
    throw '受信したZIPの照合値が送信側と異なります。'
}

if ($Check -eq 'RegisteredGame') {
    $trial = Join-Path $env:RUNNER_TEMP "registered-game-$Mode"
    $env:VAHREN_REGISTERED_GAME_TRIAL = $trial
    if ($Mode -eq 'Send') {
        New-Item -ItemType Directory -Path $trial | Out-Null
        Invoke-CampaignCheck 'editor_registered_game' 'ゲーム登録・移設 書き出し側　成功 [1-9][0-9]*、失敗 0'
        # 登録情報や作者が編集中の作品は渡さない。受け取り側でゲームを登録する。
        $parts = @('移設したゲーム', '持ち運ぶ戦闘セーブ.json', '移設確認.json')
        Compress-Archive -LiteralPath ($parts | ForEach-Object { Join-Path $trial $_ }) -DestinationPath $archive
    } else {
        Expand-Archive -LiteralPath $archive -DestinationPath $trial
        Invoke-CampaignCheck 'editor_registered_game' 'ゲーム登録・移設 受け取り側　成功 [1-9][0-9]*、失敗 0' @('--', 'resume')
    }
} elseif ($Mode -eq 'Send') {
    $env:VAHREN_CAMPAIGN_ARCHIVE = $archive
    Invoke-CampaignCheck 'editor_returning_tide_cross_host' '返し潮の灯台の地図を制作　成功 [1-9][0-9]*、失敗 0'
} else {
    $env:VAHREN_CAMPAIGN_RECEIVED = Join-Path $env:RUNNER_TEMP 'tide-received'
    Expand-Archive -LiteralPath $archive -DestinationPath $env:VAHREN_CAMPAIGN_RECEIVED
    Invoke-CampaignCheck 'editor_returning_tide_cross_host' '別ホストでの作品再生　成功 [1-9][0-9]*、失敗 0'
    Invoke-CampaignCheck 'editor_returning_tide_authored_field_results' '別ホストでの野戦の分岐　成功 [1-9][0-9]*、失敗 0'
}

$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
if ($Mode -eq 'Send') {
    "archive_name=$archiveName" | Add-Content -LiteralPath $env:GITHUB_OUTPUT
    "archive_sha256=$hash" | Add-Content -LiteralPath $env:GITHUB_OUTPUT
}
"$Mode / $env:RUNNER_NAME / archive SHA256 $hash" | Tee-Object -FilePath $env:GITHUB_STEP_SUMMARY -Append
