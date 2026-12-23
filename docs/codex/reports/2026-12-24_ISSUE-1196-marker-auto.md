# #1196 目印の「自動で進んでよい」（2026-12-24）

仕様：`docs/codex/tasks/CUTSCENE-DECIDED-2026-12-24.md` の「共通の決まり」と「1. #1196」。

## やったこと
- クリック待ちの目印に `auto`・`auto_wait` を追加（初期値3秒は書き込まない）。型と0〜60秒の範囲を検査。
- 「目印…」にチェック「オートのときは自動で進む」と「待つ秒数」（新規 `cutscene_marker_auto.gd`）。一覧に「自動 3秒」。
- 本番：オート中は、台詞の待ちと目印の秒数の長い方で進む。選択画面は通り過ぎない。子の場面の目印の `auto` は使わない。
- `auto` の目印がある場面は、台詞が無くてもオートのボタン（会話バー）を出す。

## 試験（Linux、Godot 4.7.2、xvfb）
- `check_cutscene_marker_auto.gd`：成功19、失敗0
- `editor_cutscene_marker_auto.gd`：成功26、失敗0
- 関係する既存試験105本：90本成功、15本失敗。15本は変更前のコードでも終了コードと失敗の表示が同じ。
  - editor_cutscene_{background_parallax, caption_style, emission_shapes, image_drop, motion_copy, particle_sprites, psd_drop, track_order, track_audition, trim}、editor_event_safe_delete、editor_issue_1645_frame_buffer_composite、editor_portrait_frame、editor_scenario_dialogue_pages、editor_strategy_dialogue_voice
- `tools/run_tests.ps1` は PowerShell が無い環境のため未実行。

## 画面
![目印の設定](2026-12-24_ISSUE-1196-marker-auto.png)

## 残り
- 子の演出の中の目印（#1141）と、戦闘中のオートは対象外。
