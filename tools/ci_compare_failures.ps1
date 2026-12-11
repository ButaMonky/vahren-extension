# CI 用：run_tests.ps1 の results.csv を既知の失敗一覧と照らす。
# 既知でない失敗があれば終了コード 1（-ReportOnly のときは常に 0）。既知の失敗が直っていれば知らせる（赤にはしない）。
param([Parameter(Mandatory)][string]$Csv, [Parameter(Mandatory)][string]$Known, [switch]$ReportOnly)
$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath $Csv)) { Write-Host "::error::結果表がありません。試験が始まる前に止まりました。"; exit 1 }
$knownNames = @(Get-Content -LiteralPath $Known -Encoding UTF8 | Where-Object { $_ -and $_ -notmatch '^\s*#' } | ForEach-Object { $_.Trim() })
$rows = @(Import-Csv -LiteralPath $Csv -Encoding UTF8)
$failed = @($rows | Where-Object { [int]$_.Failed -gt 0 } | ForEach-Object Test)
$unexpected = @($failed | Where-Object { $_ -notin $knownNames })
$tolerated = @($failed | Where-Object { $_ -in $knownNames })
$fixed = @($knownNames | Where-Object { $_ -notin $failed -and $_ -in @($rows.Test) })
Write-Host "試験 $($rows.Count) 本、失敗 $($failed.Count) 本（既知 $($tolerated.Count)、新規 $($unexpected.Count)）"
foreach ($n in $tolerated) { Write-Host "::warning::既知の失敗：$n" }
foreach ($n in $fixed) { Write-Host "::notice::既知の失敗が今回は通りました（不安定か修正済み）：$n" }
if ($ReportOnly) { Write-Host '（報告のみ：失敗があっても赤にしません）'; exit 0 }
if ($unexpected.Count) { foreach ($n in $unexpected) { Write-Host "::error::新しい失敗：$n" }; exit 1 }
