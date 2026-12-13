# #1645 遠い段への移動と表示の仕様補足
ISSUE-1645-sparse-layers.md を継承。editor_cutscene_layers_edge で旧上限超過の例20000が有効になったため、上限＋1を渡す。合否条件は維持。差分の全範囲は以下。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layers.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_rows.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_selection.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_sparse_layers.gd
allow: prototypes/09_strategy/tests/check_issue_1159_timeline_visible_rows.gd
allow: prototypes/09_strategy/tests/check_issue_1461_initial_timeline_layers.gd
allow: prototypes/09_strategy/tests/editor_cutscene_band_marker_snap.gd
allow: prototypes/09_strategy/tests/editor_cutscene_layers.gd
allow: prototypes/09_strategy/tests/editor_cutscene_layer_rows.gd
allow: prototypes/09_strategy/tests/editor_cutscene_reveal_band.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_gesture.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_object_selection.gd
allow: prototypes/09_strategy/tests/check_issue_1512_band_translation.gd
allow: docs/codex/reports/images/issue-1645-sparse-layers.png
allow: docs/codex/reports/2026-12-13_ISSUE-1645-sparse-layers.md
allow: prototypes/09_strategy/tests/editor_cutscene_layers_edge.gd
```
