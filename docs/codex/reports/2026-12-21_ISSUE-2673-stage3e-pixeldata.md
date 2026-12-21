# #2673 段階3e 報告：getpixeldata・putpixeldata と通しの試験

- 仕様書：docs/codex/tasks/ISSUE-2673-stage3-pixel.md（3e、9章 判断3＝A）
- 変更：`cutscene_script_pixels.gd`（札の置き場、`pixel_data_get`・`pixel_data_put`、赤青の入れ替え、仕事量の上限）、`cutscene_script_control.gd`（Lua の `obj.getpixeldata`・`obj.putpixeldata`）
- 新規：試験 `tests/cutscene_script_s3_data.gd`

## できたこと
- `obj.getpixeldata(対象[, 形式])`：中身の見えない「受け渡し札」と幅・高さを返す。`obj.putpixeldata(対象, 札, 幅, 高さ[, 形式])` で書き戻す（obj・tmp・cache・framebuffer）
- 札は Godot 側が中身を持ち、Lua からは中身が見えない。文をまたいだ札・偽造・写しの表は false。1文に8枚まで
- 札の画素はメモリ上限に数え、putpixeldata で入れた画素の合計にも1文 8,388,608 画素の上限（同じ札の繰り返しで画面が長く止まらないように）
- 形式（rgba／bgra）が違えば赤と青を入れ替える
- AviUtl2 の書き方に沿った短い文（反転、copypixel で10画素ずらす、getpixeldata→putpixeldata で写す）を、文を変えずに貼って期待の色が出ることを確かめた

## 違い・まだ
- 幅・高さは札を作った時点の大きさ
- 赤青の入れ替えは GDScript のループで、1920×1080 1回に約 155 ミリ秒。上限で1文2回ぶんまでに抑えた
- framebuffer への putpixeldata は 1920×1080 のときだけ。差分は文の最後に出る（3d と同じく、draw の後に書いても物の上には乗らない）
- 描画デバイスのある環境（Windows の作業 PC）では未確認

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s3_data（新規）：成功 56 失敗 0
- s3_pixels 80/0、s3_draw 34/0、s3_readback 70/0、s3_frame 40/0、control_api 160/0、s2_draw 68/0、cutscene_object_motion_effects 237/0
- 独立レビュー：指摘（同じ札の繰り返しの上限、警告の種類、コメント）を直した
