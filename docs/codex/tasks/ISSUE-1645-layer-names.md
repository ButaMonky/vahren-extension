# #1645 レイヤー名とオブジェクト名の分離
#1563 第1段階。7cb94ac2。実機の編集メニューにある「現在のレイヤー名を変更」と「オブジェクト名を変更」を分け、時間軸とレイヤー設定に反映する。名前は空段・複数帯のある段にも対応し、段の並べ替え・挿入・削除に追従する。既存の行試験は帯名の変更を明示し、帯名・鍵・保存再読込の検査を残して段名も検査する。2解像度、独立レビュー、範囲検査。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layers.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_names.gd
allow: prototypes/09_strategy/tests/editor_cutscene_layer_rows.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-names.md
allow: docs/codex/reports/images/issue-1645-layer-names.png
```
