# #1645 レイヤー編集の遠い段への移動
#1563 第1段階、b21453b8。AviUtl2 2.1.21a 実機でLayer100000→100003、下端Layer100006を確認。段ごとの辞書を全件作らず、展開行と使用段から表示・選択・並べ替えを計算する。開発版は最大行高48pxで1px刻みを維持するため上限131072段とする（実機上限は未確定）。表示枠は維持し長い段名を収める。従来試験は行へのアクセスと上限超過値のみ更新し、関連操作、2解像度、独立レビューを確認。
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
```
