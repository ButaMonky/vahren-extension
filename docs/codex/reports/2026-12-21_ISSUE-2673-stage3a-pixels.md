# #2673 段階3a 報告：画素の係と getpixel・putpixel・copypixel・pixeloption

- 仕様書：docs/codex/tasks/ISSUE-2673-stage3-pixel.md（新規。3a、9章はおすすめ A で作成。作者に相談中）
- 新規：`cutscene_script_pixels.gd`（画素の係）、試験 `tests/cutscene_script_s3_pixels.gd`
- 変更：`cutscene_script_control.gd`（Lua の関数・begin/finish・結果に pixels を載せる）、`cutscene_script_assets.gd`（画素用の画像・図形・コマ送りの読み込み）、`cutscene_object_motion_effects.gd`（`context["script_order"]` だけ）

## できたこと
- `obj.getpixel`・`obj.putpixel`・`obj.copypixel`・`obj.pixeloption`（type＝col/rgb/yc、get/put の対象、合成）
- 画素は Godot 側（CPU）が持ち、Lua は関数で読み書きする。書いた所は「差分」として覚え、描画リストに `"pixels"`（hash 付き）を記録する
- 上限：1回の文で 8,388,608 画素（開いた絵は2倍で数える）、差分の写しは16回まで、1コマの上限あり。画素の関数を使う文だけ命令数 210万まで
- 画素の関数を使わない文は今までと同じ（記憶も作らない）

## 注意（この段階だけの状態）
- **3a だけでは、書いた画素はまだ画面に出ない**（3b で描き手が差分を描く）。putpixel だけの文は入力を1回描く段が増えるが、見た目は同じ
- GPU にしか無い絵（立ち絵・文字など）の読み戻しは 3c、画面（framebuffer）の画素は 3d、getpixeldata/putpixeldata は 3e

## 仕様との違い
- Callable に `pixel_put`・`pixel_pending` を追加（型の変換を Godot 側でして命令数を節約）、`begin` に時刻の印を追加、pixels 命令に `prev`（枠を超えて外すとき元の画像に戻す）
- 座標の小数は切り捨て、書いていないバッファを再び描くときは pixels を出さない

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s3_pixels（新規）：成功 80 失敗 0（合格1〜14）
- 速さ：100×100 の getpixel→putpixel は約 40 ミリ秒、150×150 は約 92 ミリ秒、1画素 約43命令（作業 PC では未測定）
- control_api 160/0、s2_draw 68/0、s2_buffers 90/0、s2_load 79/0、s2_multi 66/0、s2_layer 78/0、s2_movie 98/0、cutscene_object_motion_effects 237/0、control_draw 30/0
- 独立レビュー：承認（警告の記録と大きい画像の記憶の上限、速さの試験の書き方を直した）
