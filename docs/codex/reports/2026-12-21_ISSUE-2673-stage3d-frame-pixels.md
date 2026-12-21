# #2673 段階3d 報告：画面（framebuffer）の画素

- 仕様書：docs/codex/tasks/ISSUE-2673-stage3-pixel.md（3d、4.4。触るファイルに s3_pixels 試験の1か所を追記：この仕様書はこのスレッドの持ち物で、親が追記）
- 変更：`cutscene_script_control.gd`（frm を開く前の枠取り、reads_frame、文の最後に frm の差分）、`cutscene_script_render.gd`（frm の差分を物の出力に重ねる、下の絵の読み戻し）、`cutscene_script_pixels.gd`（店の `receive_scaled`）
- 新規：試験 `tests/cutscene_script_s3_frame.gd`
- 試験の更新：`tests/cutscene_script_s3_pixels.gd` の「frm は 3d まで何もしない」の期待を、3d の動き（読み戻し前は 0、差分が1つ出る）に直した

## できたこと
- `obj.pixeloption("get","framebuffer")`／`("put","framebuffer")` で、画面（下の段を描いた絵）の画素を読み書きできる
- 下の絵を CPU に読み戻す道を新しく作った（前のコマの絵。止まった場面では届いたら描き直す）。読む物の枠は load("framebuffer") と共有で1コマ4つ
- 書いた画素は物の出力の上に重ね、下の段そのものは消さない（判断4）。透明を書いても下は消えない
- 読み戻しの失敗の道（下の絵が無い・大きさ違い）でも待ちを外す

## AviUtl2 と違う所
- frm の差分は文の最後に1回だけ出し、段階2h の決まりどおり「物の draw より下」に重なる。そのため **draw の後に frm へ putpixel しても、物の上には乗らない**（AviUtl2 では乗る）。putpixel → draw の順の文は同じ見た目
- putpixel(frm) の後に copybuffer(tmp, frm) すると、写るのは下の絵だけ（まだ出していない書き込みは入らない）
- 画面が 1920×1080 でないときは最近傍で直す（この環境では 1920×1080 だけ確かめた）。描画デバイスのある環境の非同期の道は未確認（Windows の作業 PC で未確認）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s3_frame（新規）：成功 40 失敗 0（合格1〜6 を Canvas と PreviewCanvas で、枠、失敗の道、半透明）
- s3_pixels 80/0、s3_readback 70/0、s3_draw 34/0、s2_frame 73/0、s2_layer 78/0、s2_buffers 90/0、control_api 160/0、control_draw 30/0、cutscene_object_motion_effects 237/0
- 独立レビュー：承認
