# #2673 段階4e 報告：effect と画素の関数・通しの試験

- 仕様書：docs/codex/tasks/ISSUE-2673-stage4-effect.md（4e。9章は作者の決定ですべて A）
- 新規：試験 `tests/cutscene_script_s4_pixels.gd`（実装の変更は無し）

## 確かめたこと（Canvas と PreviewCanvas の両方、画素で）
1. 途中の effect の後に getpixel で読むと、効果の後の色（1コマ遅れの読み戻し）
2. 前置きの effect の後に読むと、効果の後の色
3. putpixel で書いてから effect を掛けると、書いた画素にも効果が掛かる
4. multiobject の中で effect を使っても、各回が正しい色で並ぶ
5. AviUtl2 の書き方の短い文を貼って動く：(a) 時刻で暗くする効果、(b) 古い項目名 "color" を使った縁取り、(c) load → effect → draw で円形に並べる
6. 段階2・3の試験は変わらず通る

## 違い・まだ
- Windows の作業 PC では未確認（Linux xvfb で確認）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s4_pixels（新規）：成功 30 失敗 0
- s4_draw 103/0、s4_route 44/0、s4_route_draw 14/0、s4_plan 28/0、s4_names 212/0、s3_pixels 80/0、s3_readback 70/0、s3_frame 40/0、s3_data 56/0、s2_multi 66/0、cutscene_object_motion_effects 237/0
- 独立レビュー：承認
