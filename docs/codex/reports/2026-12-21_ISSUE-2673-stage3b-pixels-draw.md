# #2673 段階3b 報告：書いた画素を画面に出す

- 仕様書：docs/codex/tasks/ISSUE-2673-stage3-pixel.md（3b、3.4・3.5）
- 変更：`cutscene_script_render.gd`（make_stage が pixels を受け取る、plan_of の "pixels"、描き手が差分を描く、`pixel_texture_count()`）
- 新規：`shaders/cutscene_script_pixels.gdshader`（印が 0 の所は捨て、それ以外は差分の色で置き換え）、試験 `tests/cutscene_script_s3_draw.gd`
- 試験の更新：`tests/cutscene_script_s3_pixels.gd` の1行（putpixel だけの文の `plan.final` が input → pass。3b で差分を重ねた回になるため。仕様の触る欄の外）

## できたこと
- putpixel・copypixel で書いた画素が画面に見える（obj・tmp・cache。frm は 3d）
- 差分の絵は hash で使い回し、使わなくなったら捨てる。比べる値には hash だけを入れ、毎コマ描き直しにならない

## 違い・まだ
- 物の元の絵（input）を下地にするときは中心合わせ（ふつうは同じ大きさなので差は出ない）
- 店（読み戻しの記憶）を段に渡すのは 3c

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s3_draw（新規）：成功 34 失敗 0（合格1〜5 を Canvas と PreviewCanvas の両方で、半透明も）
- s3_pixels 80/0、s2_draw 68/0、s2_buffers 90/0、s2_poly 85/0、s2_frame 73/0、s2_layer 78/0、control_draw 30/0、cutscene_object_motion_effects 237/0、cutscene_unified_band_effects 50/0
- 独立レビュー：承認（下地の合わせ方のコメントを直した）
