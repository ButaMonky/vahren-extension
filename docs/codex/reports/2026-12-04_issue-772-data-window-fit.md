# 報告：#772 データの窓が画面の下にはみ出す
- 担当：Claude。起点 `a3f4da36879b61f752e1d3d23b2933f091b82bd1`、枝 `claude/data-window-fit`。
- 変更：`prototypes/09_strategy/scripts/editor/editor_main.gd`（`open_data_window` と新しい `_popup_data_window`）、新規 `tests/editor_data_window_fit.gd`、この報告書。

## 原因
- 各タブの中身（この地図・地形の種類・効果）を VBox にそのまま入れていたので、一番長いタブの中身の高さがそのまま窓の高さになり、`popup_centered()` で画面より大きく開いて OK ボタンが画面の外に出ていた。

## したこと
- 各タブの中身を ScrollContainer（横は無し）で包み、長いタブはタブの中でスクロールする。タブの名前（この地図・地形の種類・効果）は今まで通り（ScrollContainer の名前にした）。
- 窓は画面の 85% までの大きさ（目安 960×720）で真ん中に開く（`popup_centered_clamped`、`max_size`）。

## 試験
- 新規 `tests/editor_data_window_fit.gd`：16/0（1920×1080・1366×768 で、3つのタブとも窓と OK ボタンが画面の中、タブの名前、スクロールの中）。**起点では 10/6 で失敗**（窓・OK ボタンがはみ出す）ことを確かめた。
- 今あるデータの窓の試験：editor_terrain_panel 42/0、editor_effects_panel 38/0、editor_map_settings 39/0、editor_tile_variants 20/0、editor_map_check_split_focus 19/0。

## 確認できないこと
- Windows の実際の画面での見え方（スクロールの出方）。
