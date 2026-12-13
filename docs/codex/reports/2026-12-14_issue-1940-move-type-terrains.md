# #1940 動き方：地形ごとの速さ・戦場ごとの動き方・上限を増やす

## したこと
- 原作の移動の型（地形ごとの速さ）を移すための土台（仕様 TASK-005b_move-types.md §0）。
- `effect_data.gd`：動き方の定義に `terrains`（地形の id ごと）と `even` を読む。
- `battle_sim.gd`：
  - `move_cell` が印の後に `terrains` を掛ける。`even` の動き方は地形の重さで遅くしない（重さ 10 から）。
  - `stage_move_types`：戦場の `move_types` を作品の動き方に足す。
  - 追加できる動き方を 6 → 40（`MAX_MOVE_TYPES`）。
- `battle_checkpoint.cpp`：途中保存の読み込みの検査も 40 まで。

## 確かめたこと
- `tests/check_issue_1940_move_type_terrains.gd`（成功 11。動き方 40 個の途中保存は、前のライブラリでは失敗し、新しいライブラリで通る）。
- `check_move_types`（成功 20）、照合値：`check_effects` 82ce807572a4cf71・`check_climb` 13ab8986ad71cb77・`check_terrain_effects` e98d8714e5bed192・`check_effect_data`（成功 31）・`check_determinism` cb28a9fe94cc8b20（変わらない）。
