# #811 水を塗っても平らな青い板になる → 「水を塗ると少し掘る」

## 決めたこと（おすすめで進めた）
- 地形の筆・鉛筆・エアブラシの設定に **「水を塗ると少し掘る（岸を作る）」**（既定オン）と **「掘る深さ」**（既定 2）を足した。
- 水・浅瀬・マグマ・毒沼など素材で「液体」の地形を塗ると、**その一筆で塗った所を同じ水面にそろえ**、まわりより「掘る深さ」だけ低くする。
  - 水面 ＝ 一筆で塗ったマスの「元の高さ − 掘る深さ」のいちばん低い値。だから坂の上から塗っても水面は平ら。
  - すでに水だった所は、その高さを水面の候補にする（前からある池につなげると、その水面に合わせる）。
  - 塗らなかった所（まばら・守り）は掘らない。元に戻すと高さも戻る。
- 複数レイヤーの地図では、高さの書き先がちがうのでまだ掘らない。

選ばなかった案：「堀・川を引く」専用の道具は、なぞる線・幅・岸の傾きなど決めることが多いので、まず筆の選択で足りるかを見る（必要なら別の Issue）。

## 変えたファイル
- `scripts/editor/tool_terrain.gd`：`_dig_water()`（一筆の水面を決めて高さを書く）
- `scripts/editor/terrain_paint_options.gd`：設定欄
- `scripts/editor/terrain_paint_engine.gd`：既定値
- `tests/editor_terrain_dig_water.gd`：新しい試験

## 試験
editor_terrain_dig_water 8/0、editor_terrain_binary 37/0、editor_terrain_layout 88/0、editor_terrain_paint 30/0、editor_terrain_palette 74/0、editor_tile_variants 20/0、editor_paint_target_cube 44/0、editor_clipboard 104/0、editor_cover_side 28/0 ほか。
editor_authoring 32/2・editor_terrain_maker 24/1 は本線でも同じく落ちる。
