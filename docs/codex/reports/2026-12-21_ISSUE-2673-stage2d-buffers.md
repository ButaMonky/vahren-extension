# #2673 段階2d 報告：仮想バッファ・キャッシュ

- 仕様書：docs/codex/tasks/ISSUE-2673-stage2-script-draw.md（5章 2d、判断2A：物ごと・1回の実行の中だけ）
- 変更：`cutscene_script_control.gd`（tmp・cache の大きさの記録、load("tempbuffer") の切り出し）、`cutscene_script_render.gd`（描く回の並び plan_of、子画面 BufferPass の入れ子、解放、上限）、`cutscene_object_filter_chain.gd`（release・再描画の呼び出し）
- 新規：`shaders/cutscene_script_blend.gdshader`（下の絵を読む合成モード。仕様書の範囲に追記）、試験 `tests/cutscene_script_s2_buffers.gd`

## できたこと
- `setoption("drawtarget","tempbuffer",w,h)` で tmp に描き、`load("tempbuffer")` で物の画像にする
- cache:名前（16個まで）、`copybuffer`（描かずに参照を渡す）、`clearbuffer`（色・大きさ）
- 最後の自動の描画（draw_state が偽で物の画像を差し替えたとき）
- 上限：描く回 32、1物 16,777,216 画素、全体 33,554,432 画素。超えたら描かずにログを1回

## まだ・違い
- drawpoly を tmp・cache へ描くのは未対応（draw だけ）
- `clearbuffer("frm", 色)` の下敷きは 2h で
- 合成モードの alpha_add 系は加算、alpha_max・alpha_sub は通常で代用
- 大きさ0のバッファへの描画は描かない（独立レビューの指摘で直した）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s2_buffers（新規）：成功 90 失敗 0（独立レビューの指摘で、cache 17個目・描く回32・画素数の上限・大きさ0の試験を本物にした）
- s2_poly 85/0、s2_draw 68/0、control_api 160/0、control_draw 30/0、motion_effects 237/0、unified_band_effects 50/0
