param(
    [Parameter(Mandatory)]
    [ValidateSet('Send', 'Receive')]
    [string] $Mode
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$release = 'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip'
$digest = '731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953'
$engine = Join-Path $env:RUNNER_TEMP 'godot-4.7.2'
$archive = Join-Path $env:RUNNER_TEMP 'tide-campaign.zip'
$project = Join-Path $PSScriptRoot '../prototypes/09_strategy'

Invoke-WebRequest -Uri $release -OutFile "$engine.zip"
if ((Get-FileHash -LiteralPath "$engine.zip" -Algorithm SHA256).Hash -ne $digest) {
    throw 'Godot download digest mismatch.'
}
Expand-Archive -LiteralPath "$engine.zip" -DestinationPath $engine
$godot = Join-Path $engine 'Godot_v4.7.2-stable_win64_console.exe'
$env:APPDATA = Join-Path $env:RUNNER_TEMP 'vahren-test-profile'
& $godot --version
& $godot --headless --path $project --import *> "$engine-import.log"
if ($LASTEXITCODE -ne 0) {
    Get-Content "$engine-import.log" -Tail 60
    throw 'Godot resource import failed.'
}

if ($Mode -eq 'Send') {
    $env:VAHREN_CAMPAIGN_ARCHIVE = $archive
    $successPattern = '返し潮の灯台の地図を制作　成功 [1-9][0-9]*、失敗 0'
} else {
    $env:VAHREN_CAMPAIGN_RECEIVED = Join-Path $env:RUNNER_TEMP 'tide-received'
    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $env:VAHREN_CAMPAIGN_SHA256) {
        throw 'Received scenario digest differs from the author host.'
    }
    Expand-Archive -LiteralPath $archive -DestinationPath $env:VAHREN_CAMPAIGN_RECEIVED
    $successPattern = '別ホストでの作品再生　成功 [1-9][0-9]*、失敗 0'
}
function Invoke-CampaignCheck([string] $test, [string] $pattern) {
    $log = Join-Path $env:RUNNER_TEMP "$test.log"
    & $godot --headless --path $project --script "res://tests/$test.gd" *> $log
    $exitCode = $LASTEXITCODE
    Get-Content -LiteralPath $log
    if ($exitCode -ne 0 -or -not (Select-String -LiteralPath $log -Pattern $pattern -Quiet) -or
        (Select-String -LiteralPath $log -Pattern 'ERROR|NG:|leaked' -Quiet)) {
        throw "Portable campaign $Mode / $test failed."
    }
}

Invoke-CampaignCheck 'editor_returning_tide_cross_host' $successPattern
if ($Mode -eq 'Receive') {
    Invoke-CampaignCheck 'editor_returning_tide_authored_field_results' '別ホストでの野戦の分岐　成功 [1-9][0-9]*、失敗 0'
}
$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
if ($Mode -eq 'Send') {
    "archive_sha256=$hash" | Add-Content -LiteralPath $env:GITHUB_OUTPUT
}
"$Mode / $env:RUNNER_NAME / archive SHA256 $hash" | Tee-Object -FilePath $env:GITHUB_STEP_SUMMARY -Append
