# #2673 段階3c 報告：GPU にしか無い絵の読み戻し

- 仕様書：docs/codex/tasks/ISSUE-2673-stage3-pixel.md（3c、3.5・3.6、9章の決定はすべて A）
- 変更：`cutscene_script_pixels.gd`（店に待ち・1コマの枠・settled・届いた合図・receive/fail）、`cutscene_script_render.gd`（readback の描く回、描き手の読み戻し）、`cutscene_script_control.gd`（readback 命令に番号と物の鍵）、`cutscene_canvas.gd`（画面ごとの店、止まった場面の描き直し、`pixels_settled()`）
- 新規：試験 `tests/cutscene_script_s3_readback.gd`

## できたこと
- 立ち絵・文字・図形など、GPU にしか無い絵を getpixel で読める。前のコマの絵を読み戻すので、動いている場面では1コマ遅れる（判断2）
- 止まった場面では、読み戻しが届いたら同じ時刻で描き直して正しくする（3回まで）
- `pixels_settled()`：読み戻しが全部届いたかを返す（書き出しなどで最初のコマが透明にならないよう、真になるまで描き直して使う。判断9）
- 店（読み戻しの記憶）は画面ごと。Canvas と PreviewCanvas が混ざらない（判断10）。present() で空にする
- 読み戻しが失敗する道（子画面が無い・大きさ違い・木の外）でも待ちを外し、`pixels_settled()` が偽のまま残らない

## 違い・まだ
- 描画デバイスがある環境では `texture_get_data_async`、無ければ `get_image()`。この環境（opengl3）では get_image の道だけを確かめた。Windows の作業 PC では未確認
- 半透明の縁の色は、読み戻しの方法によって透明度を掛けた形で読めることがある（補正なし）
- 同じ時刻への手動の seek では描き直しの回数を戻さない（仕様どおり）
- 画面（framebuffer）の画素は 3d、getpixeldata/putpixeldata は 3e

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s3_readback（新規）：成功 70 失敗 0（合格1〜12 を Canvas と PreviewCanvas で、失敗の道4通り）
- s3_pixels 80/0、s3_draw 34/0、s2_draw 68/0、s2_buffers 90/0、s2_frame 73/0、s2_layer 78/0、s2_movie 98/0、control_api 160/0、control_draw 30/0、cutscene_object_motion_effects 237/0、cutscene_unified_band_effects 50/0
- 独立レビュー：指摘（待ちの外し漏れ、コールバックの束縛先、コメント）を直した
