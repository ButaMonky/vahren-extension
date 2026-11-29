# 高さエディターの完成確認

## 操作と修正

| 操作 | 結果 |
| --- | --- |
| 高さモードで試験戦闘を開始 | ヘルプのすぐ右に移し、専用だった上端の1行を地図に戻した。ボタンと「地図」メニューの両方から起動できる。 |
| ベジェパスで高さを決める | 下段を覆う設定窓を断面の窓と同じ位置・大きさに合わせた。1920×1080で上端は648から720、高さは420から300ピクセル。サイズ変更、確定、取消も確認。 |
| 真上・斜め、2画面の左右で描く | 仕切り越しのドラッグを開始した側で確定できる。数値欄、選択の取っ手、坂・崖の始点、ブラシの輪郭、表示を切り替えたときの地図の更新を確認した。 |
| パスからマスを求める | 中心線に近いマス、その距離と道のどの位置かを共通処理で返す。将来の地形道具は選んだマスを0/1で使える。高さのぼかしはその後で計算する。 |

## 風見峠での実測

Godot 4.7.2、1920×1080。既存パスの幅を左右7マスにして、ぼかしを0→3→6→3→0マスと変更した。更新は入力から描画までの5回の中央値。開く時間は各表示で1回の参考値。

| 表示 | ぼかし変更（前 → 後） | 高さ設定を開く（前 → 後） |
| --- | ---: | ---: |
| 斜め1画面 | 213.9 → 103.5 ms | 505.2 → 359.9 ms |
| 真上＋斜め | 67.9 → 19.7 ms | 654.9 → 252.7 ms |

10入力すべてで高さ配列が修正前と一致し、両表示とも取消で高さ・地形・足場が元に戻った。風見峠の作業ファイルの内容も一致した。

![風見峠の2画面と下段に合わせたパスの高さ設定](images/height-editor-completion-split.png)

## 風見峠で試す手順

1. 高さモードで風見峠を開き、「表示」で真上と斜めの2画面にする。
2. 「ベジェパスで高さを決める」を開き、左右の幅を7マスにする。
3. ぼかしを0→3→6マスと変え、両方の地図の高さを見てから「キャンセル」を押す。
4. ウィンドウの大きさを変えてから再び高さ設定を開き、下段の上端と確定ボタンの位置を確認する。

## ほかの処理

| 測った処理 | 結果 |
| --- | --- |
| 地図の形（256×256、直径25で4マス、一筆の描画完了中央値） | 71.8 → 16.5 ms。 |
| パスの範囲計算（256×256、半幅6／24／64マス） | 28.3／480.2／4919.7 ms → 26.4／58.7／164.8 ms。道の広さに応じて計算を切り替える。 |
| パスから外れたポインターの判定 | 10.15 → 0.035 ms。道の形や幅を変えるまで範囲を再利用する。 |
| 高さを調整するフィルター（512×512） | 2130.5 → 77.4 ms。高さの分布を再利用する。 |
| 斜めの地形の境目の色付け（風見峠、64×27） | 19～38 → 6.8～7.7 ms。同じ12区画の地面画像が一致した。 |

白黒と色帯の真上表示では、同じ色の横続きのマスをまとめて描く。風見峠の足場の表示オン・オフを含む4条件で、比較範囲（1100×385ピクセル）に画素の差はなかった。

512×512・10レイヤーの地図は、描画27.2 ms、移動31.6 ms、ノイズ適用360.5 ms、保存507.3 ms、開き直し2361.3 ms（それぞれ今回の大地図試験）。大きな地図の読込とノイズ全体の適用には待ち時間が残る。

## 全試験で見つけた問題

- 2画面で地図上に重なる数値欄をドラッグすると、仕切りで値が頭打ちになっていた。数値欄がドラッグを最後まで受け取るようにした。
- 真上の地図で高さの色分け・通行・崖・守り・等高線が地面の裏に隠れる場合を修正した。整数の高さで等高線の段を判定し、間隔6の高度30でも太い線が正しく出るようにした。坂・崖のShift直線は始点も含めるようにした。
- 断面の幅だけ変えたときは選んだ効き方を使い、ぼかしやカーブを指定した場合はその設定を使う。なぞっている間は効く範囲だけ着色する。
- レイヤーを開き直したときの色タグと、ノイズの簡単設定から詳細に切り替えたときの初期値を揃えた。フィルターを閉じた際に残る部品と、断面数値欄の確定・Escで出るエラーを修正した。
- ブラシの共通設定、選択メニューの7操作、選択の置き換え、折りたたみパネル、数値の直接入力、プリセット名の入力は現在の操作で検査する。保存したガイド・レイヤーは実ファイルを開き直して照合した。

## 試験

全106本合格。件数を出す試験は計5180件成功、失敗0。残る10本は規定の完了行で判定した。まとめて1回実行し、失敗分と変更の影響がある試験を再確認した。範囲検査の自己試験25件と、ローカルの音源を使う2本の診断も実行した。

| 照合試験 | 照合値 |
| --- | --- |
| check_determinism | `cb28a9fe94cc8b20` |
| check_switch | `cff916ab0a8e1e91` |
| check_strategy | `dcedb91280542acf` |
| check_climb | `13ab8986ad71cb77` |
| check_effects | `82ce807572a4cf71` |
| check_terrain_effects | `e98d8714e5bed192` |
| check_move_types | `e451754a4e21329a` |

範囲検査には、共用の描画部品を含むエディターの既存許可範囲（TASK-065）を使用した。

結果：OK 44 件、NG 0 件

<details><summary>試験別の最終結果</summary>

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| check_climb | 15 | 0 |
| check_determinism | 合格 | 0 |
| check_effect_data | 31 | 0 |
| check_effects | 22 | 0 |
| check_history | 22 | 0 |
| check_move_types | 20 | 0 |
| check_path_footprint | 28 | 0 |
| check_strategy | 合格 | 0 |
| check_structures | 合格 | 0 |
| check_switch | 合格 | 0 |
| check_terrain_effects | 16 | 0 |
| check_terrain_library | 合格 | 0 |
| curve_core | 5 | 0 |
| edge_slopes | 10 | 0 |
| editor_adjust | 6 | 0 |
| editor_authoring | 34 | 0 |
| editor_autosave | 6 | 0 |
| editor_brush_blur_visible | 25 | 0 |
| editor_brush_fixes | 15 | 0 |
| editor_canvas_menu_audit | 24 | 0 |
| editor_check | 合格 | 0 |
| editor_clipboard | 104 | 0 |
| editor_codex_01 | 40 | 0 |
| editor_contours | 21 | 0 |
| editor_cursors | 36 | 0 |
| editor_curve | 76 | 0 |
| editor_curve_repeat | 13 | 0 |
| editor_edge_slopes | 4 | 0 |
| editor_effects_panel | 38 | 0 |
| editor_empty_workspace | 42 | 0 |
| editor_endpoint_repeat | 118 | 0 |
| editor_filters | 8 | 0 |
| editor_footprint | 10 | 0 |
| editor_footprint_speed | 57 | 0 |
| editor_fort | 合格 | 0 |
| editor_gimmick | 合格 | 0 |
| editor_gimp_keys | 118 | 0 |
| editor_gradient_maps | 14 | 0 |
| editor_guides_history | 11 | 0 |
| editor_height_brush | 29 | 0 |
| editor_height_fix | 22 | 0 |
| editor_height_tools | 29 | 0 |
| editor_height_ui | 894 | 0 |
| editor_history | 34 | 0 |
| editor_image_import | 7 | 0 |
| editor_large_map | 3 | 0 |
| editor_layer_mask | 16 | 0 |
| editor_layer_ops | 8 | 0 |
| editor_layer_panel_fixes | 16 | 0 |
| editor_layer_size | 7 | 0 |
| editor_layers_core | 21 | 0 |
| editor_map_settings | 39 | 0 |
| editor_map_tabs | 86 | 0 |
| editor_marks | 合格 | 0 |
| editor_mask | 24 | 0 |
| editor_menu_merge | 157 | 0 |
| editor_modes | 143 | 0 |
| editor_more_paint | 18 | 0 |
| editor_noise | 14 | 0 |
| editor_noise_easy | 78 | 0 |
| editor_noise_stack | 25 | 0 |
| editor_number_slider | 81 | 0 |
| editor_objects | 合格 | 0 |
| editor_overlay_speed | 45 | 0 |
| editor_paint_engine | 65 | 0 |
| editor_paint_tools | 58 | 0 |
| editor_path_editing | 30 | 0 |
| editor_path_height | 14 | 0 |
| editor_path_height_tool | 90 | 0 |
| editor_paths | 10 | 0 |
| editor_pattern_paths | 24 | 0 |
| editor_pick_measure | 70 | 0 |
| editor_precision | 51 | 0 |
| editor_quickmask_panel | 14 | 0 |
| editor_section | 78 | 0 |
| editor_section_fixes | 13 | 0 |
| editor_section_line | 187 | 0 |
| editor_section_link | 53 | 0 |
| editor_section_prop | 81 | 0 |
| editor_section_scale | 107 | 0 |
| editor_select_menu | 118 | 0 |
| editor_selection_core | 70 | 0 |
| editor_selection_rest | 11 | 0 |
| editor_selection_tools | 96 | 0 |
| editor_shape_presets | 82 | 0 |
| editor_shape_tool | 79 | 0 |
| editor_slim_panels | 88 | 0 |
| editor_slope_bulk | 36 | 0 |
| editor_speed | 10 | 0 |
| editor_split_gestures | 22 | 0 |
| editor_split_overlays | 58 | 0 |
| editor_split_view | 51 | 0 |
| editor_symmetry | 81 | 0 |
| editor_terrain_eraser | 18 | 0 |
| editor_terrain_panel | 42 | 0 |
| editor_tile_import | 56 | 0 |
| editor_tile_make | 43 | 0 |
| editor_tool_audit | 180 | 0 |
| editor_top_view | 118 | 0 |
| editor_transform_tools | 12 | 0 |
| editor_zoom_out | 72 | 0 |
| erosion_core | 4 | 0 |
| layer_core | 22 | 0 |
| map_v2 | 6 | 0 |
| noise_core | 17 | 0 |
| paint_core | 58 | 0 |

</details>
