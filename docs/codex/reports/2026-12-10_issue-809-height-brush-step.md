# #809 高さの筆が強すぎる → 一筆ごとに少しずつ盛る

## 何が起きていたか
高さモードの筆（標準モード・不透明度100%）は、なぞったマスを一筆で「描画の高さ」（既定は海面+16＝80）に直接そろえていた。高さ4の堀の内側をなぞると、一回で80の柱になった。

## 決めたこと（おすすめで進めた）
- 筆・エアブラシ・インクに **「一筆で変える高さ」**（既定 2）を足した。一回なぞるごとに、描画の高さへ向けてこの量までだけ近づく。
  - 描画の高さはそのまま **上限（下げるときは下限）** になる。何回なぞっても越えない。
  - 0 にすると今までどおり一気に描画の高さまで変わる。
  - 効くのは「標準・比較（明）・比較（暗）」だけ。「加算・減算・乗算」は量を自分で決めるモードなので変えない。
- 鉛筆・塗りつぶし・グラデーション・消しゴム・マスクの濃さは、ちょうどその値にする道具なので制限しない。
- 描画の高さの見本の説明（ツールチップ）に「筆はこの高さを上限として少しずつ近づける」と書いた。

選ばなかった案：既定のモードを「加算」に変える案は、描画の高さの意味（目標の高さ）が道具ごとに変わってしまうのでやめた。

## 変えたファイル
- `native/core/paint_core.{h,cpp}`、`native/godot/paint_native.cpp`：`step_limit`（C++ の計算）
- `scripts/editor/height_workbench.gd`：既定値・対象の道具・設定欄
- `scripts/editor/height_stroke.gd`：マスクの濃さは制限しない
- `scripts/editor/paint_swatches.gd`：説明文
- `bin/libbattle.*`：組み立て直し（Linux / Windows）
- `tests/editor_height_brush_step.gd`：新しい試験

## 試験
- editor_height_brush_step 14/0（4→6→8→10、上限を越えない、加算・消しゴムには効かない など）
- paint_core 58/0、editor_height_ui 904/0、editor_height_brush 29/0、editor_layer_mask 16/0、check_paint_patch_rows 2/0、editor_brush_blur_visible 25/0、editor_modes 171/0、layer_core 22/0
- editor_number_slider 80/1 は本線でも同じ1件が落ちる（今回とは関係なし）
