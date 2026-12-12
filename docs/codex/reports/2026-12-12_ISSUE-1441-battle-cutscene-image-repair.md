# 作業報告 #1441 戦場演出の壊れた画像を修復する

起点 `73d44692`。担当 Codex。作業枝 `codex/1441-battle-cutscene-image-repair`。本線 `prototypes-02-09`。作業仕様は `docs/codex/tasks/ISSUE-1441-battle-cutscene-image-repair.md`。取り込み結果は [#1441](https://github.com/ButaMonky/vahren-extension/issues/1441) に記録する。

## 受入結果

- 起点では同じ地図を参照する2拠点の画像帯で、PNGの名前を残して中身を壊すと、作品検査に指摘が出ず配布できた。
- 作品検査で各拠点の該当帯を区別し、既存の修復窓で選んだ拠点の地図コピーだけを更新した。元の地図と画像のハッシュ、正常な別の帯、壊れた候補を拒む動作を確認した。
- 修復した作品を保存し、厳格読込して配布した。元画像を別名にして配布先を移し、戦闘の地図読込と演出の画像読込で同梱した修復画像と正常画像を開き、ハッシュも照合した。
- 配布後に壊したPNGは厳格読込で拒否した。編集用読込から指摘を修復し、再配布した作品を厳格読込できた。

## 試験

Godot 4.7.2 を `--headless --audio-driver Dummy` で実行。独立レビューで画像帯の識別条件の問題を指摘され、戦場の参照に合わせて修正した。再レビューで取り込みを止める指摘なし。

| 試験 | 合格 |
| --- | ---: |
| editor_issue_1441_battle_cutscene_image_repair | 29 |
| editor_issue_1426_battle_cutscene_audio_repair | 23 |
| editor_issue_1137_map_asset_repair | 19 |
| editor_issue_1137_bundled_sheet_repair | 24 |
| check_scenario_asset_repair | 84 |
| check_portable_scenario | 27 |
| check_export_blocks_inspector_errors | 59 |
| editor_issue_1422_nested_audio_repair | 29 |
| editor_issue_1420_corrupt_shot_images | 27 |

作品検査と修復窓の操作は自動試験で実施した。描画結果の目視、物理マウス、別PCでの実行は未確認。

#1420 の既存試験では、破損PNGの修復前の下見でデコーダーの診断が出た。今回の専用試験は標準エラーなし。
