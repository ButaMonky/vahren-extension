# 演出のクリック待ちと下見・再開

## 1. まとめ

#630 の第1段階（#635 の TASK-114）。タイムラインに「ラベル」と「クリック待ち」を置ける。試遊ではクリック・Enterなどで進む。制作の下見では指定秒数で進み、再生操作で待ちを解いたり、すべての待ちを飛ばしたりできる。保存した待ちの状態で再開すると、止まっていた画面に戻る。

起点 `1a1e541713d23beac644585e50d133594134232a`。作業場所 `%LOCALAPPDATA%/Temp/vahren-lua-author-reference-671`。

| 確認 | 結果 |
| --- | --- |
| 目印 | 古い目印はラベルとして表示。クリック待ちは色とひし形、縦の点線で区別する。同じ時刻にラベルとクリック待ちは置けるが、クリック待ち2つは検査で弾く |
| 試遊 | 先頭と終点にも置ける。長いフレームでも最初の待ちで止まり、待っている間は絵の時刻を固定。待ち以外のクリックで終了しない |
| 入れ子 | 開始位置を0.2秒ずらした部品は、親が待っている間もそのコマを保つ |
| 保存・再開 | クリック待ちのある演出では本線の時刻、待ちを含む経過、何番目の待ちかを復元。待ちのない既存作品の保存状態と「次へ」ボタンは従来どおり |
| 下見 | 待ち秒数の編集、Undo・Redo、保存し再読込、逆方向のシーク、再生位置の進み方、待ちを飛ばすチェックを確認 |

今回は待ち時間を計算する基盤まで。親が止まっていても子が独立して動く設定、ループ、往復には引き続き #630 の第2段階が必要。戦闘の演出の時刻は現行のまま。

![クリック待ちで止まった下見。1.10秒のひし形と2.60秒のラベル](images/2026-12-04_issue-630-stop-markers.png)

## 2. 専用試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `check_cutscene_clock.gd` | 13 | 0 |
| `check_event_view_click_wait.gd` | 17 | 0 |
| `editor_cutscene_stop_markers.gd` 実画面1920×1080 | 12 | 0 |

変更前の目印検査では未知の種類、待ち秒数の誤り、同時刻の停止重複が通った。新しい時刻計算の試験で3件の失敗を確認し、検査を実装して0件になった。

## 3. 関連試験と既存の問題

演出・イベント画面の関連79本と、旧来の演出を含む戦略セーブの関連2本を一括実行した。最終ログと個別再試験をあわせて81本、成功2,197件・失敗0件。7本の照合値に関係するnativeと地図の読み書きは変更していない。

| 一括の自動集計で別に確認したもの | 結果 |
| --- | --- |
| 目印、粒子キャッシュ、背景のカメラ追従 | 既存の終了行の表記が集計に合わない。終了コード0、ログは19・13・39成功、失敗0 |
| マントの制作と移設 | 一時コピーから報告書の試遊作品が欠けていた。実際の素材フォルダを指定して31成功・0失敗 |
| 古い演出の編集 | 本線でも12成功・2失敗。試験の操作先を現行の「字幕の本文」と複数行欄に合わせ、編集・保存の期待は維持。16成功・0失敗 |
| 粒子の風・空気抵抗 | 本線でも5成功・1失敗。既存の一時停止ボタンの接頭記号を許容するよう操作先の検索だけ変更。6成功・0失敗 |

強化した待ち再開の試験と画面記録の確認は、該当する2本だけを改めて実行した。

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-630-stop-markers.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-630-stop-markers.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/strategy/cutscene_clock.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_clock.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_clock.gd.uid（許可：prototypes/09_strategy/scripts/strategy/cutscene_clock.gd.uid）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_sample.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_sample.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_event_view.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event_view.gd）
OK  prototypes/09_strategy/tests/check_cutscene_clock.gd（許可：prototypes/09_strategy/tests/check_cutscene_clock.gd）
OK  prototypes/09_strategy/tests/check_cutscene_clock.gd.uid（許可：prototypes/09_strategy/tests/check_cutscene_clock.gd.uid）
OK  prototypes/09_strategy/tests/check_event_view_click_wait.gd（許可：prototypes/09_strategy/tests/check_event_view_click_wait.gd）
OK  prototypes/09_strategy/tests/check_event_view_click_wait.gd.uid（許可：prototypes/09_strategy/tests/check_event_view_click_wait.gd.uid）
OK  prototypes/09_strategy/tests/editor_cutscene_legacy_drafts.gd（許可：prototypes/09_strategy/tests/editor_cutscene_legacy_drafts.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_particle_wind.gd（許可：prototypes/09_strategy/tests/editor_cutscene_particle_wind.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_stop_markers.gd（許可：prototypes/09_strategy/tests/editor_cutscene_stop_markers.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_stop_markers.gd.uid（許可：prototypes/09_strategy/tests/editor_cutscene_stop_markers.gd.uid）
結果：OK 16 件、NG 0 件
~~~
