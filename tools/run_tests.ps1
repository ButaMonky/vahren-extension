# エディターの合格試験を一時コピーで実行する。個別実行は -Tests editor_zoom_out。
# -ShardIndex 0..N-1 -ShardCount N で試験を N 分割した 1 組だけ回す（CI 用）。-ExtraArgs は Godot に足す引数（例 '--audio-driver Dummy'）。
# ログと結果表は表示した一時フォルダーに残す。音源を使う手動測定は対象外。
param([string[]]$Tests, [string]$Godot, [string]$LogDir, [string]$ExtraArgs = '', [int]$ShardIndex = 0, [int]$ShardCount = 1)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
if (!$Godot) {
    $Godot = (Get-ChildItem "$env:LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_*/Godot_v4.7.2-stable_win64_console.exe" | Select-Object -First 1).FullName
}
if (!(Test-Path -LiteralPath $Godot -PathType Leaf)) { throw 'Godot 4.7.2 のコンソール版を -Godot で指定してください。' }
if (!$LogDir) { $LogDir = Join-Path ([IO.Path]::GetTempPath()) ('vahren-tests-' + [guid]::NewGuid().ToString('N')) }
$LogDir = [IO.Path]::GetFullPath($LogDir)
if (Test-Path -LiteralPath $LogDir) { throw "出力先には新しいフォルダーを指定してください $LogDir" }
$project = Join-Path $LogDir 'prototypes/09_strategy'
[void][IO.Directory]::CreateDirectory($project)
Write-Host "試験の出力 $LogDir"
$files = git -C $root -c core.quotepath=false ls-files --cached --others --exclude-standard -- prototypes/09_strategy
if ($LASTEXITCODE) { throw '試験対象の一覧を取得できませんでした。' }
foreach ($file in $files) {
    $source = Join-Path $root $file
    if (!(Test-Path -LiteralPath $source -PathType Leaf)) { continue }
    $dest = Join-Path $LogDir $file
    [void][IO.Directory]::CreateDirectory((Split-Path $dest))
    [IO.File]::Copy($source,$dest,$true)
}
[void][IO.Directory]::CreateDirectory("$LogDir/docs")
Copy-Item -LiteralPath "$root/docs/editor-guide.md" -Destination "$LogDir/docs"
[void][IO.Directory]::CreateDirectory("$project/.godot")
[IO.File]::WriteAllText("$project/.godot/extension_list.cfg","res://battle.gdextension`nres://addons/luaAPI/luaAPI.gdextension`n")
$golden = [ordered]@{
    check_determinism='cb28a9fe94cc8b20'; check_switch='cff916ab0a8e1e91'
    check_strategy='1b723762c6ff281a'; check_climb='13ab8986ad71cb77'
    check_effects='82ce807572a4cf71'; check_terrain_effects='e98d8714e5bed192'
    check_move_types='e451754a4e21329a'
}
$prefix = @{
    check_determinism='CHECKSUM '; check_switch='CHECKSUM '; check_strategy='同じ種で同じ結果：'
    check_climb='階段あり：'; check_effects='効果ありの照合値：'; check_terrain_effects='地形の効果の照合値：'; check_move_types='動き方の照合値：'
}
$terminal = @{
    check_determinism='別の種で違う結果：はい'; check_switch='同じ種で同じ結果：はい'
    check_strategy='セーブして読み直しても続きが同じ：はい'; check_structures='決着 3198 刻み winner=1'
    check_terrain_library='確認済み：同種の草地には縁なし、砂に接した四方向には縁あり。'
    editor_check='保存して読み直しても同じ：はい'; editor_marks='保存して読み直しても同じ：はい'
    editor_objects='取り込んだ物が使える：はい'; editor_gimmick='台本の書き出しと読み直しが同じ：はい'; editor_fort='砦の試験　失敗 0 件'
}
$available = @(Get-ChildItem -LiteralPath "$project/tests" -Filter '*.gd' | Where-Object {
    ($_.BaseName -match '^(editor_|check_)' -or $_.BaseName -in @('paint_core','layer_core','curve_core','noise_core','map_v2','edge_slopes','erosion_core','cover_core','terrain_id_name','lua_trusted')) -and $_.BaseName -notin @('check_audio','check_fx_gap')
} | ForEach-Object BaseName)
# pwsh -File から渡すときのため、コンマ区切りの1引数も分けて受け取る。
if ($Tests) { $Tests = @($Tests | ForEach-Object { $_ -split ',' } | Where-Object { $_ }) }
if (!$Tests) { $Tests = @($golden.Keys) + @($available | Where-Object { !$golden.Contains($_) } | Sort-Object) }
if ($ShardCount -gt 1) { $all = @($Tests); $Tests = @(for ($i = 0; $i -lt $all.Count; $i++) { if ($i % $ShardCount -eq $ShardIndex) { $all[$i] } }) }
foreach ($name in $Tests) { if ($name -notin $available) { throw "指定した試験がありません $name" } }
function Invoke-Godot([string]$Name,[string]$Arguments) {
    $profile = Join-Path $LogDir "profiles/$Name"
    [void][IO.Directory]::CreateDirectory($profile)
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName=$Godot
    $start.WorkingDirectory=$project
    $start.Arguments="$ExtraArgs $Arguments".Trim()
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardOutput=$true
    $start.RedirectStandardError=$true
    $start.StandardOutputEncoding=[Text.Encoding]::UTF8
    $start.StandardErrorEncoding=[Text.Encoding]::UTF8
    $start.EnvironmentVariables['APPDATA']=$profile
    $start.EnvironmentVariables['LOCALAPPDATA']=$profile
    $p=[Diagnostics.Process]::Start($start)
    try {
        $stdout=$p.StandardOutput.ReadToEndAsync()
        $stderr=$p.StandardError.ReadToEndAsync()
        if (!$p.WaitForExit(300000)) {
            # Windows のコンソール版が起動したゲーム本体も同時に終了する。
            $null = taskkill.exe /PID $p.Id /T /F
            $p.WaitForExit()
        }
        $raw=$stdout.Result + "`n" + $stderr.Result
        [IO.File]::WriteAllText("$LogDir/$Name.txt",$raw)
        $lines = ($raw -replace '\x1b\[[0-9;]*[a-zA-Z]','') -split '\r?\n'
        $bad = @($lines | Where-Object { $_ -match '(?i)(^\s*(?:(?:SCRIPT |USER )?ERROR|FATAL|(?:Parse|Compile) Error)|\bleaked\b|resources still in use|RID allocations? .*in use|(?:^|[\s：、])(?<!(?:^|[^\d])0\s)NG(?!\s*0\b)\b|失敗\s*[1-9]|[:：]\s*いいえ|できませんでした)' })
        if ($p.ExitCode -ne 0 -or $bad.Count) {
            $excerpt = @(if ($bad.Count) { $bad | Select-Object -First 5 } else { $lines | Where-Object { $_ } | Select-Object -Last 5 })
            throw "$Name 失敗（終了 $($p.ExitCode)）`n$($excerpt -join [Environment]::NewLine)"
        }
        return $lines
    } finally { $p.Dispose() }
}
$null = Invoke-Godot 'import' '--headless --import'
$window = '--windowed --resolution 1920x1080 --rendering-driver opengl3'
# ポインターを使う既存試験は開始前にカーソルをキャンバス外へ置く。
[IO.File]::WriteAllText("$LogDir/pointer.gd",@'
extends SceneTree
func _initialize() -> void:
    for i in 5: await process_frame
    root.warp_mouse(Vector2(285,190))
    for i in 5: await process_frame
    quit()
'@)
$results = @()
$failures = @()
foreach ($name in $Tests) {
    try {
        if ($name -in @('editor_height_ui','editor_section_line')) {
            $null = Invoke-Godot "pointer-$name" "$window --script `"$LogDir/pointer.gd`""
        }
        $mode = if ($name.StartsWith('editor_') -or $name -in @('check_terrain_library','terrain_id_name')) { $window } else { '--headless' }
        $lines = @(Invoke-Godot $name "$mode --script res://tests/$name.gd")
        $hash = ''
        if ($golden.Contains($name)) {
            $entry = @($lines | Where-Object { $_.StartsWith($prefix[$name]) -and $_ -match 'hash=' })
            if ($entry.Count -ne 1 -or $entry[0] -notmatch 'hash=([0-9a-f]+)\b') { throw "$name 照合値が取得できませんでした。" }
            $hash = $Matches[1]
            if ($hash -cne $golden[$name]) { throw "$name 照合値が変わりました 期待 $($golden[$name]) 実際 $hash" }
        }
        $count = '合格'
        if ($terminal.ContainsKey($name)) {
            if ($terminal[$name] -notin $lines) { throw "$name 完了行がありません。" }
        } else {
            $summary = $lines | Where-Object { $_ -match '(?:成功|OK)\s*(\d+)(?:\s*件)?[、,]\s*(?:失敗|NG)\s*0\b' } | Select-Object -Last 1
            if ($summary -and $summary -match '(?:成功|OK)\s*(\d+)') { $count = $Matches[1] }
            else {
                # 「11 OK / 0 NG」の形の結果行も受け付ける
                $summary = $lines | Where-Object { $_ -match '(\d+)\s*OK\s*/\s*0\s*NG\b' } | Select-Object -Last 1
                $count = if ($summary -and $summary -match '(\d+)\s*OK') { $Matches[1] } else { '' }
            }
            if (!$count -or [int]$count -lt 1) { throw "$name 成功数を確認できませんでした。" }
        }
        Write-Host "$name  成功 $count  失敗 0  $hash"
        $results += [pscustomobject]@{Test=$name; Success=$count; Failed=0; Hash=$hash}
    } catch {
        if ($_.Exception.Message -match '照合値が変わりました') { throw }
        $failures += $name
        Write-Host $_.Exception.Message
        $results += [pscustomobject]@{Test=$name; Success=''; Failed=1; Hash=''}
    }
    $results | Export-Csv -LiteralPath "$LogDir/results.csv" -NoTypeInformation -Encoding UTF8
}

if ($failures.Count) { throw ('再確認する試験 ' + ($failures -join ', ')) }
