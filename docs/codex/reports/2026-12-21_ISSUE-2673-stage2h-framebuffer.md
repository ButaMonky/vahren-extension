# #2673 段階2h 報告：フレームバッファ（下の絵）

- 仕様書：docs/codex/tasks/ISSUE-2673-stage2-script-draw.md（5章 2h、触るファイルを追記）
- 変更：`cutscene_canvas.gd`（下の絵の子画面）、`cutscene_script_render.gd`（下の絵の読み出し・copybuffer/clearbuffer の "frm"）、`cutscene_script_control.gd`、`cutscene_script_assets.gd`（読む物を1コマ4個まで数える）、`cutscene_object_motion_effects.gd`（数える鍵を渡す）
- 新規：試験 `tests/cutscene_script_s2_frame.gd`

## できたこと
- 下の絵＝その物より下の段の物を重なり順に描いた、舞台と同じ大きさの子画面。描画面を持つ物はその出力を合成モード付きで、持たない物（背景など）はもう一度描く
- 下の絵が要る物だけ子画面を作り、要らなくなったら捨てる。1コマに読めるのは4つまで（5つ目以降は false、ログ1回）
- `obj.load("framebuffer")`、`obj.copybuffer` の "frm"（元・先）、`obj.clearbuffer("frm", 色)`
- 透明度を保たない（既定）と透明な所が黒く不透明になる（AviUtl と同じ）

## 違い・まだ
- 動く場面では下の絵が1コマ遅れることがある（仕様で許した範囲）
- 粒子（パーティクル）が下の絵に混ざることがある、下の絵の画素は舞台の画素数の上限に数えない、入れ子の中では下の絵が空（独立レビューの気づき、今は直さない）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s2_frame（新規）：成功 73 失敗 0（仕様の合格試験 1〜6、5つ目の読む物の確認を含む）
- control_api 160/0、s2_draw 68/0、s2_poly 85/0、s2_buffers 90/0、s2_load 79/0、s2_text 76/0、s2_multi 66/0、control_draw 30/0、motion_effects 237/0、unified_band_effects 50/0
- tests/cutscene*.gd 全体：既知の2本（cutscene_layer_order_pixels、cutscene_person_cast_fixture）以外は成功
- 独立レビュー：指摘（範囲・5つ目の確認）を直した
- 落とし穴：GDScript で `dict.key` と書いた鍵は StringName になり、Lua に渡すとスクリプトが全部止まる。`dict["key"]` で直した
