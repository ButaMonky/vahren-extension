param([string]$Launcher = (Join-Path $PSScriptRoot '../prototypes/09_strategy/遊ぶ.bat'))

$ErrorActionPreference = 'Stop'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('vahren-first-launch-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixture | Out-Null
$localAppData = Join-Path $fixture 'winget'
$installed = Join-Path $localAppData 'Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64.exe'
New-Item -ItemType Directory -Path (Split-Path -Parent $installed) -Force | Out-Null
$trace = Join-Path $fixture 'trace.txt'
$launcherSource = (Resolve-Path -LiteralPath $Launcher).Path
# 起動コマンドの代わりに準備と起動の順序を記録する。実機確認は別に行う。
$probe = Join-Path $fixture 'FakeGodot.cs'
@"
using System;
using System.IO;
class FakeGodot {
    public static int Main(string[] args) {
        string trace = Environment.GetEnvironmentVariable("VAHREN_TEST_TRACE");
        string project = args[Array.IndexOf(args, "--path") + 1];
        string cache = Path.Combine(project, ".godot");
        if (Array.IndexOf(args, "--import") < 0) {
            File.AppendAllText(trace, "play\n");
            return 0;
        }
        File.AppendAllText(trace, "import\n");
        string mode = Environment.GetEnvironmentVariable("VAHREN_TEST_IMPORT");
        if (mode == "nonzero") { Console.WriteLine("simulated failure"); return 7; }
        Directory.CreateDirectory(Path.Combine(cache, "imported"));
        File.WriteAllText(Path.Combine(cache, "extension_list.cfg"),
            "res://battle.gdextension\nres://addons/luaAPI/luaAPI.gdextension\n");
        File.WriteAllText(Path.Combine(cache, "global_script_class_cache.cfg"), "classes");
        File.WriteAllText(Path.Combine(cache, "imported", "world.ctex"), "texture");
        File.WriteAllText(Path.Combine(cache, "imported", "title.ctex"), "texture");
        if (mode == "logged") Console.Error.WriteLine("ERROR: simulated failure");
        return 0;
    }
}
"@ | Set-Content -Encoding ascii $probe
$compiler = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
& $compiler /nologo /target:exe "/out:$installed" $probe
if ($LASTEXITCODE) { throw '試験用の実行ファイルを作れません' }

function Invoke-Fixture($Tag, $Mode) {
    $project = Join-Path $fixture ('日本語 の配布 ' + $Tag)
    if (-not (Test-Path -LiteralPath $project)) {
        New-Item -ItemType Directory -Path $project | Out-Null
        Copy-Item -LiteralPath $launcherSource -Destination (Join-Path $project 'play.bat')
        foreach ($dir in @('data/strategy', 'assets/illustrations')) {
            New-Item -ItemType Directory -Path (Join-Path $project $dir) -Force | Out-Null
        }
        'path="res://.godot/imported/world.ctex"' | Set-Content -Encoding ascii (Join-Path $project 'data/strategy/world.png.import')
        'path="res://.godot/imported/title.ctex"' | Set-Content -Encoding ascii (Join-Path $project 'assets/illustrations/river_gate_twilight.png.import')
    }
    if ($Mode -eq 'missing') {
        Remove-Item -LiteralPath (Join-Path $project '.godot/imported/title.ctex')
        $Mode = 'ok'
    }
    [IO.File]::WriteAllText($trace, '')
    $previous = @($env:LOCALAPPDATA, $env:VAHREN_TEST_TRACE, $env:VAHREN_TEST_IMPORT)
    Push-Location -LiteralPath $project
    try {
        $env:LOCALAPPDATA = $localAppData
        $env:VAHREN_TEST_TRACE = $trace
        $env:VAHREN_TEST_IMPORT = $Mode
        $message = & cmd.exe /d /c 'play.bat < nul' 2>&1 | Out-String
        $code = $LASTEXITCODE
    } finally {
        $env:LOCALAPPDATA, $env:VAHREN_TEST_TRACE, $env:VAHREN_TEST_IMPORT = $previous
        Pop-Location
    }
    if ($code -eq 0) {
        $deadline = [DateTime]::UtcNow.AddSeconds(4)
        while ([DateTime]::UtcNow -lt $deadline -and !([IO.File]::ReadAllText($trace).Contains("play"+[char]10))) {
            Start-Sleep -Milliseconds 40
        }
    }
    @{
        Code = $code
        Trace = [IO.File]::ReadAllText($trace).Trim() -split '\r?\n' -join ','
        HasLog = Test-Path -LiteralPath (Join-Path $project '.godot/vahren-play-import.log')
        Message = $message
    }
}

$checks = 0
function Assert-Launch($Case, $Expected, $Label, [switch]$Fails) {
    $correctExit = ($Case.Code -ne 0) -eq $Fails.IsPresent
    if (!$correctExit -or $Case.Trace -ne $Expected -or ($Fails -and !$Case.HasLog)) {
        throw "$Label。終了値 $($Case.Code)、記録 '$($Case.Trace)'。$($Case.Message)"
    }
    $script:checks++
    Write-Output ('OK ' + $Label)
}

Assert-Launch (Invoke-Fixture '初回' 'ok') 'import,play' '初回は素材を取り込んでから起動'
Assert-Launch (Invoke-Fixture '初回' 'ok') 'play' '準備済みなら起動だけ'
Assert-Launch (Invoke-Fixture '初回' 'missing') 'import,play' 'タイトル画像のキャッシュが欠けたら準備し直す'
Assert-Launch (Invoke-Fixture '終了値' 'nonzero') 'import' '終了値が失敗なら出力を残して起動を中止' -Fails
Assert-Launch (Invoke-Fixture '出力' 'logged') 'import' '終了値が0でもエラー出力があれば中止' -Fails
Assert-Launch (Invoke-Fixture '出力' 'ok') 'import,play' '失敗した準備を次の起動でやり直す'
Write-Output ('Windows の初回起動：成功 {0}、失敗 0' -f $checks)
