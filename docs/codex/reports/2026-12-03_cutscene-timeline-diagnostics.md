# 作品検査から演出の音切れとカメラの重なりを開く

[作業仕様と提出PR　Issue #298](https://github.com/ButaMonky/vahren-extension/issues/298)

## できるようになったこと

「作品の検査…」に場面名、時刻、対象の帯が表示される。「問題の場所へ」を押すと、その場面の帯を選んだ状態で指定時刻を下見できる。警告は作品の保存や試遊を妨げない。

![鐘の音源が尽きる1.75秒と全景が隠れる2.50秒を示す作品検査](2026-12-03_cutscene-timeline-diagnostics.png)

| 項目 | 確認結果 |
| --- | --- |
| 音源が尽きる時刻 | 1秒の鐘を素材の0.25秒から、場面の1.00秒で再生すると1.75秒を案内。分割した帯は分割前の素材時計で計算する |
| カメラの重なり | 全景が近景に隠れる2.50秒を案内。3本重なる場合もその時刻に実際に映るカメラ名と一致した |
| 正常な作例 | 音源の短い切り出し、無音の帯、フェードアウト後の無音、カメラが端で接する切り替えは警告0件 |
| 入れ子 | 埋め込みでは親の帯に映る区間だけを調べる。子の音切れを親の2.25秒へ換算した。別場面を参照する演出は定義元の場面で検査する |
| 検査から移動 | 警告のボタンから対象イベント・場面・トラック・時刻に到達。検査と移動の前後で作品データと未保存状態が一致した |

## 変更ファイルと呼び出し方

- `prototypes/09_strategy/scripts/strategy/cutscene_timeline_diagnostics.gd` の `inspect(shot, lengths)` は、帯の番号・時刻・説明を返す。音源の長さは1回の作品検査で共有する辞書に保存する。
- 同じフォルダの `scenario_project_inspector.gd` は時間の警告を既存の検査結果の後に載せる。`strategy_map_editor.gd` は再生位置が指定された警告から開くときに、その秒数へ移動する。
- `prototypes/09_strategy/tests/editor_cutscene_timeline_diagnostics.gd` は試験用に1秒のWAVを生成し、実際の検査一覧と編集画面を操作する。報告書と画面写真は `docs/codex/reports/` に収録。

## 試験

Windows、Godot 4.7.2。各試験は `--headless --audio-driver Dummy --path prototypes/09_strategy --script res://tests/<試験名>.gd` で実行し、終了コードはすべて0。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| editor_cutscene_timeline_diagnostics | 22 | 0 |
| check_strategy_project_inspector | 30 | 0 |
| editor_story_route_inspector | 9 | 0 |
| check_cutscene_trim | 33 | 0 |
| editor_cutscene_trim | 25 | 0 |
| check_story_external_audio | 12 | 0 |
| check_scenario_asset_repair | 84 | 0 |
| editor_scenario_asset_repair | 43 | 0 |
| check_cutscene_compositions | 23 | 0 |
| check_cutscene_composition_refs | 11 | 0 |
| 合計 | 292 | 0 |

- 画面付きのCompatibility描画でも専用試験を実行。画像保存を含め23件成功、失敗0件。
- 追加の形式確認では、FFmpegで生成した1秒のOGGとMP3をそれぞれ素材の0.50秒から使い、場面の0.25秒で開始した。実際のデコーダーが返した長さはどちらも1.000000秒、検出時刻は0.750000秒。帯を0.65秒で終えると警告が消えた。
- 作品に保存される設定と戦闘計算の変更はなく、戦闘の照合値7本は対象外。

Issue #298 の変更範囲を一時仕様書に転記し、起点コミットとの差分を tools/check_scope.py で検査した。出力は「結果：OK 6 件、NG 0 件」。

## 画面で試す手順

1. 戦略地図エディターの「イベントを作る」から演出の場面を開く。短い音素材を指定し、音の帯の終了を素材より後に置く。
2. 同じ場面に2本のカメラの帯を作り、再生区間を一部重ねる。戦略地図に戻って「作品の検査…」を押す。
3. 警告を選んで「問題の場所へ」を押し、選択された帯と再生時刻を確認する。音の帯を縮め、カメラの区間を隣り合わせにすると両方の警告が消える。

## 判定の範囲

音量キーと再生可能な長さから、音が必要なのに素材が尽きる区間を調べる。録音そのものに含まれる静寂は対象外。素材の欠落は既存の修復機能が扱う。埋め込んだ子は親の編集画面で扱うため、警告には子の帯名を記し、移動先には対応する親の帯を選ぶ。

## 作業記録

- 担当　Codex
- ブランチ　`codex/cutscene-timeline-diagnostics` → `prototypes-02-09`
- 起点　`5ef9547a9a65a53a95e935b86fd72aa92725921d`
- 作業コピー　`C:/Users/Saito/AppData/Local/Temp/vahren-timeline-diagnostics-298`
- 実装と試験　`cfbfe8a` 作品検査から音源の終わりとカメラが隠れる時刻を開けるようにする
