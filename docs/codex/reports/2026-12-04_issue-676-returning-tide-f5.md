# #676・#643 「返し潮の灯台」の攻城をF5から再開する

- 担当　本体配下 Codex
- 起点　`prototypes-02-09` の `43b5fb8252f893e208b2fc2ba686aa5ad777888c`
- 作業枝　`codex/tide-campaign-f5`
- [戦役の報告](2026-12-04_issue-643-returning-tide-campaign.md)

## 結果

舟組と烽火隊の両方で、通常タイトルから始めて野戦に勝ち、開通・乗っ取り・浮上を経て灯台城を攻めた。門が傷んだ段階でF5を入力し、「保存してタイトルへ」から「続きから（ロード）」→「すばやく 0」を選んだ。再開時は一時停止し、保存した時点の刻み・門の体力・戦闘記録の全バイトが一致した。

| 勢力 | F5の刻み | 保存・再開時の門体力 | 門の破損 | 中庭への入城 | 勝利 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 汐杭の舟組（西） | 157 | 687.9 / 700 | 407 | 475 | 1274 |
| 岬守の烽火隊（東） | 143 | 687.9 / 700 | 454 | 541 | 1691 |

勝利して戦略に戻ると、同じ枠から戦闘中の記録が外れ、勝利後の戦略状態へ進んだ。その枠をタイトルから開き直して、城の領有、人材の位置、残った兵、経験値、レベルが勝利直後と同じことを確認した。両勢力とも固有の結末に到達した。

| 試験 | 成功／失敗 |
| --- | ---: |
| Godot 4.7.2 ヘッドレス | 107／0 |
| Windows 1920×1080 実描画（Radeon、OpenGL互換描画） | 107／0 |
| 変更範囲 | 2／0 |

専用試験は既存の戦役試験を継承し、攻城の区間にF5とタイトルからのロードを足した。入力は実際のキー処理に通し、タイトルと保存画面はボタンの押下を試験から送った。戦闘の決着は通常の自動指揮を使った。ゲームのソース、既存の戦役データや試験に差分はない。

## 試験の入口

Godot 4.7.2 のコンソール実行ファイルを `$TideGodot` に指定し、リポジトリの最上位から専用の PowerShell プロセスで実行する。試験は新規の専用フォルダー内にある空の保存枠を確認してから始まる。

```powershell
$TideProfile = Join-Path $env:LOCALAPPDATA ('Temp/vahren-tide-f5-profile-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($TideProfile) | Out-Null
$env:VAHREN_TIDE_F5_PROFILE = $TideProfile
$env:APPDATA = $TideProfile
$env:LOCALAPPDATA = $TideProfile
& $TideGodot --headless --path prototypes/09_strategy --script res://tests/check_returning_tide_f5.gd
```

今回の対象は同じゲーム環境内でのタイトルへの中断・再開と、両勢力の攻城勝利。別PCへ作品とF5枠を一緒に移した後の再開、各戦闘の敗北・撤退・時間切れの再開は #676 の点検に残る。

```scope
allow: prototypes/09_strategy/tests/check_returning_tide_f5.gd
allow: docs/codex/reports/2026-12-04_issue-676-returning-tide-f5.md
```
