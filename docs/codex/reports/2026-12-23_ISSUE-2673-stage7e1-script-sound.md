# #2673 段階7e-1 報告：台本から効果音を鳴らす（鳴らす部分とゲーム画面）

- 仕様書：docs/codex/tasks/ISSUE-2673-stage7e-script-sound.md（決めごと6点とも A に作者決定 2026-12-23。独立点検の指摘10点を反映）
- 変更（scripts/strategy/）：`cutscene_canvas.gd`（台本の音を集めて鳴らす・止める・一時停止）、`cutscene_sample.gd`（残像・モーションブラーの過去の時刻では集めない、テキストの `<?…?>` に物の id を渡す）、`cutscene_script_control.gd`（Lua に `sound.play`・`sound.stop`）、`scenario_event_view.gd`（1行）
- 新規：`cutscene_script_sound.gd`、試験 `tests/cutscene_script_s7_sound_values.gd`・`tests/cutscene_script_s7_sound_game.gd`

## できたこと
- 台本で `sound.play("thunder", {volume=60, pan=-80, speed=150})` と書くと効果音が鳴る。`sound.stop()` で全部、`sound.stop("名前")` でその音を止める
- 鳴らせる音：音の帯の名前（name→title→id の順に探す）、作品の sounds フォルダのファイル、同梱の4つ（thunder・rumble・rain_loop・water_rush）。フォルダの外（`..`・絶対パスなど）は読まない
- 台本は毎コマ動くが、同じ物の同じ名前は「呼び始めた時」に1回だけ鳴る。同じ音は5つ、全部で32まで重なる
- 30秒を超えるファイルは鳴らさない。速さを下げて30秒を超える分は30秒で止める
- 一時停止で止まり、再開で続きから。場面が変わっても鳴りかけは最後まで鳴る
- 残像・モーションブラー・場面を出し直した時・同じ時刻の描き直しでは二重に鳴らない
- 書き出しでは鳴らない。保存形式は変わらない

## 制限
- 編集画面の下見（7e-2）と、持ち運びで sounds フォルダを写す（7e-3）はまだ
- 見えない（不透明度0・マスク）入れ子の場面の台本の音は、クリック待ちの後にもう一度鳴ることがある（7e-2 で見る）
- 長さを調べる時と鳴らす時にファイルを2回読む（64 MiB まで）

## 試験（Godot 4.7.2、Linux xvfb、opengl3、音の装置なし。leaked・SCRIPT ERROR なし）
- s7_sound_values（新規）68/0、s7_sound_game（新規）24/0（鳴らした記録を値で確かめる）。過去の時刻を集めない処理を外すと落ちることを確認
- 回帰：s5・s6（audio 94）・s7 の全部、control_api 160、object_motion_effects 237、motion_blur 26、window_roundtrip 876、check 系の音の試験：失敗 0
- editor_cutscene_audio_mix（2）・audio_pan・bundled_audio（9）・check_audio（SCRIPT ERROR で止まらない）は変更前でも同じ。check_issue_1137 は変更前から時々1件落ちる
- 独立レビュー：承認（小さい指摘3点は上の制限に記載）
