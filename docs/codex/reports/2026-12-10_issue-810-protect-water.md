# #810 高さの筆で水のマスも上がり、宙に浮いた水ができる → 「水のマスは変えない」

## 決めたこと（おすすめで進めた）
- 高さを描く道具の設定に **「水のマスは変えない」**（既定オン）を足した。
  - 水・浅瀬・マグマ・毒沼など、素材で「液体」になっている地形のマスは、高さの筆で変わらない。堀のまわりの土地を盛っても、水は水面のまま残る。
  - 水の高さも変えたいときはチェックを外す。
- 効く道具：筆・鉛筆・インク・消しゴム（PaintNative の一筆）と、エアブラシ・塗りつぶし・グラデーション・ぼかし。
- レイヤーマスクの濃さを塗るときは守らない（マスクは高さではないため）。

選ばなかった案：「水面の高さを保ったまま地面だけ動かす」は、水と地面が同じマスにあるわけではないので、結局「水のマスを動かさない」と同じになる。地形の守り（マスク）を自動で作る案は、作者が気づかないうちに守りが増えて混乱するのでやめた。

まだ効かない所：坂・段々・段差をなおすなどの古い高さの道具（tool_height の一部）には入れていない。必要なら別の Issue で。

## 変えたファイル
- `scripts/editor/height_stroke.gd`：`protect_liquid()`（液体のマスの重みを0にする）
- `scripts/editor/height_paint_tools.gd`：エアブラシなども同じ守りを使う
- `scripts/editor/height_workbench.gd`：`protect_water` と設定欄
- `tests/editor_height_protect_water.gd`：新しい試験

## 試験
editor_height_protect_water 6/0、editor_height_ui 904/0、editor_height_brush 29/0、editor_height_brush_step 14/0、editor_layer_mask 16/0、editor_menu_merge 175/0、editor_paint_tools 58/0、editor_quickmask_panel 14/0、editor_selection_core 70/0、editor_speed 10/0、editor_zoom_out 72/0、editor_symmetry 78/0、editor_tool_audit 228/0。残る2件は「33 ms 以内」の速さの試験。
