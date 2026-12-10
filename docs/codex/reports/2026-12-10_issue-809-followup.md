# #809 の追い込み：クイックマスクと既存の試験

#809（PR #1230）で筆に「一筆で変える高さ」（既定 2）を足したあと、試験をまとめて回して次の2つを見つけた。

1. **クイックマスクの筆にも量の制限がかかっていた**（不具合）。クイックマスクの濃さは一筆で決めた濃さにするので、`selection_extras.gd` で制限を外した。
2. **描画の高さちょうどに塗ることを前提にした既存の試験**が落ちていた（editor_brush_fixes・editor_gimp_keys・editor_layers_core・editor_paint_engine・editor_paint_tools・editor_quickmask_panel・editor_selection_rest・editor_speed・editor_selection_core・editor_zoom_out）。どれも共通の起動処理 `tests/editor_menu_merge.gd` の `start_editor()` を使うので、そこで制限を外した（試験の目的は量の制限ではないため）。量の制限そのものは `tests/editor_height_brush_step.gd` で確かめている。

## 試験
editor_menu_merge 175/0、editor_brush_fixes 15/0、editor_paint_tools 58/0、editor_quickmask_panel 14/0、editor_selection_rest 11/0、editor_speed 10/0、editor_selection_core 70/0、editor_zoom_out 72/0、editor_gimp_keys 111/1・editor_layers_core 20/1・editor_paint_engine 64/1（残りの1件はどれも「33 ms 以内」など作業用の環境の速さの試験）。
editor_terrain_maker 24/1・editor_path_height_tool 99/3 は #809 より前の本線（a2faa26）でも同じく落ちる。
