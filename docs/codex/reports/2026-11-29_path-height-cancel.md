# ベジェパスの高さ設定をキャンセルしたときの検証

PR #112 を取り込んだ `9ccc6d0` を使用。Windows で高さモードの独立ウィンドウを開き、ベジェの縦断曲線を動かして実際に地図の高さが変わってから検証した。

| 操作 | 窓が閉じる | 全マスの高さ・地形が元どおり | 取り消し・やり直し履歴が元どおり |
| --- | --- | --- | --- |
| Windows がクリック先のウィンドウを特定した上で実際のマウス入力を送る | ○ | ○ | ○ |
| 自動試験で独立窓のボタンをクリック | ○ | ○ | ○ |
| 同じボタンの `pressed` 信号を直接送る | ○ | ○ | ○ |

従来の試験では、別のアプリがポインターの下にあるときにも Godot の子窓に押下・解放イベントを送っていた。調査時にはボタンに入力イベントが届いた一方、マウスの下にある部品は空で、ボタンの押下信号は出なかった。独立窓を前に出して Windows 上のクリック先がその窓であることを確認すると、変更前のエディターでもキャンセルが成立した。

自動試験ではこのケースの間だけ親窓を最前面にし、OS のクリック先と Godot 上のボタンの両方を確認する。クリック経由と信号経由でそれぞれ新しく下見を作り、窓・高さ・地形・履歴を照合する。失敗時もその下見を破棄し、後続の試験を独立させた。対象ファイルは `prototypes/09_strategy/tests/editor_path_height_tool.gd`。キャンセル処理は既存のものを使用する。

## 全試験

高さモード完成時と同じ108本を `tools/run_tests.ps1` で一括実行した。初回は106本合格。次の2本は個別に修正して再実行した。

- `editor_codex_01` は物を削除する試験の5×4マスの選択が残り、その外の四角と連結範囲を塗れなかった。図形の試験に入る前に選択を解除した。従来の期待値を保持した。
- `editor_top_view` は、1マスの地形ブラシの輪郭だけが出て、対象マスの中央に下見が表示されなかった。実際に塗るマスの内側も薄く表示するよう `brush_tools.gd` を修正した。隣のマスと比較する既存の画素試験で確認した。地形モードの関連試験 `editor_terrain_binary` も別に37項目合格。

下表は個別の再確認も含む最終結果。成功数の「合格」は所定の完了行を照合する形式を表す。

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| `check_determinism` | 合格 | 0 | cb28a9fe94cc8b20 |
| `check_switch` | 合格 | 0 | cff916ab0a8e1e91 |
| `check_strategy` | 合格 | 0 | dcedb91280542acf |
| `check_climb` | 15 | 0 | 13ab8986ad71cb77 |
| `check_effects` | 22 | 0 | 82ce807572a4cf71 |
| `check_terrain_effects` | 16 | 0 | e98d8714e5bed192 |
| `check_move_types` | 20 | 0 | e451754a4e21329a |
| `check_effect_data` | 31 | 0 | — |
| `check_history` | 22 | 0 | — |
| `check_paint_patch_rows` | 2 | 0 | — |
| `check_path_footprint` | 28 | 0 | — |
| `check_structures` | 合格 | 0 | — |
| `check_terrain_library` | 合格 | 0 | — |
| `curve_core` | 5 | 0 | — |
| `edge_slopes` | 10 | 0 | — |
| `editor_adjust` | 6 | 0 | — |
| `editor_authoring` | 34 | 0 | — |
| `editor_autosave` | 6 | 0 | — |
| `editor_brush_blur_visible` | 25 | 0 | — |
| `editor_brush_fixes` | 15 | 0 | — |
| `editor_canvas_menu_audit` | 24 | 0 | — |
| `editor_check` | 合格 | 0 | — |
| `editor_clipboard` | 104 | 0 | — |
| `editor_codex_01` | 40 | 0 | — |
| `editor_contours` | 21 | 0 | — |
| `editor_cursors` | 36 | 0 | — |
| `editor_curve` | 76 | 0 | — |
| `editor_curve_repeat` | 13 | 0 | — |
| `editor_drop_layers` | 4 | 0 | — |
| `editor_edge_slopes` | 4 | 0 | — |
| `editor_effects_panel` | 38 | 0 | — |
| `editor_empty_workspace` | 42 | 0 | — |
| `editor_endpoint_repeat` | 118 | 0 | — |
| `editor_filters` | 8 | 0 | — |
| `editor_footprint` | 28 | 0 | — |
| `editor_footprint_speed` | 57 | 0 | — |
| `editor_fort` | 合格 | 0 | — |
| `editor_gimmick` | 合格 | 0 | — |
| `editor_gimp_keys` | 118 | 0 | — |
| `editor_gradient_maps` | 14 | 0 | — |
| `editor_guides_history` | 11 | 0 | — |
| `editor_height_brush` | 29 | 0 | — |
| `editor_height_fix` | 22 | 0 | — |
| `editor_height_tools` | 29 | 0 | — |
| `editor_height_ui` | 894 | 0 | — |
| `editor_history` | 34 | 0 | — |
| `editor_image_import` | 7 | 0 | — |
| `editor_large_map` | 3 | 0 | — |
| `editor_layer_mask` | 16 | 0 | — |
| `editor_layer_ops` | 8 | 0 | — |
| `editor_layer_panel_fixes` | 16 | 0 | — |
| `editor_layer_size` | 7 | 0 | — |
| `editor_layers_core` | 21 | 0 | — |
| `editor_map_settings` | 39 | 0 | — |
| `editor_map_tabs` | 86 | 0 | — |
| `editor_marks` | 合格 | 0 | — |
| `editor_mask` | 24 | 0 | — |
| `editor_menu_merge` | 157 | 0 | — |
| `editor_modes` | 143 | 0 | — |
| `editor_more_paint` | 18 | 0 | — |
| `editor_noise` | 14 | 0 | — |
| `editor_noise_easy` | 78 | 0 | — |
| `editor_noise_stack` | 25 | 0 | — |
| `editor_number_slider` | 81 | 0 | — |
| `editor_objects` | 合格 | 0 | — |
| `editor_overlay_speed` | 45 | 0 | — |
| `editor_paint_engine` | 65 | 0 | — |
| `editor_paint_tools` | 58 | 0 | — |
| `editor_path_editing` | 30 | 0 | — |
| `editor_path_height` | 14 | 0 | — |
| `editor_path_height_tool` | 102 | 0 | — |
| `editor_paths` | 10 | 0 | — |
| `editor_pattern_paths` | 24 | 0 | — |
| `editor_pick_measure` | 70 | 0 | — |
| `editor_precision` | 51 | 0 | — |
| `editor_quickmask_panel` | 14 | 0 | — |
| `editor_section` | 78 | 0 | — |
| `editor_section_fixes` | 13 | 0 | — |
| `editor_section_line` | 187 | 0 | — |
| `editor_section_link` | 53 | 0 | — |
| `editor_section_prop` | 81 | 0 | — |
| `editor_section_scale` | 107 | 0 | — |
| `editor_select_menu` | 118 | 0 | — |
| `editor_selection_core` | 70 | 0 | — |
| `editor_selection_rest` | 11 | 0 | — |
| `editor_selection_tools` | 96 | 0 | — |
| `editor_shape_presets` | 82 | 0 | — |
| `editor_shape_tool` | 79 | 0 | — |
| `editor_slim_panels` | 88 | 0 | — |
| `editor_slope_bulk` | 36 | 0 | — |
| `editor_speed` | 10 | 0 | — |
| `editor_split_gestures` | 22 | 0 | — |
| `editor_split_overlays` | 58 | 0 | — |
| `editor_split_view` | 51 | 0 | — |
| `editor_symmetry` | 81 | 0 | — |
| `editor_terrain_eraser` | 18 | 0 | — |
| `editor_terrain_panel` | 42 | 0 | — |
| `editor_tile_import` | 56 | 0 | — |
| `editor_tile_make` | 43 | 0 | — |
| `editor_tool_audit` | 180 | 0 | — |
| `editor_top_view` | 118 | 0 | — |
| `editor_transform_tools` | 12 | 0 | — |
| `editor_zoom_out` | 72 | 0 | — |
| `erosion_core` | 4 | 0 | — |
| `layer_core` | 22 | 0 | — |
| `map_v2` | 6 | 0 | — |
| `noise_core` | 17 | 0 | — |
| `paint_core` | 58 | 0 | — |

合計 108/108本合格、戦闘の照合値7本一致。
