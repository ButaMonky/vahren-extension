# #1645 #1461 A案の表示行数
#1563 第1段階、57739c13。作者が実機調査後に指定。初めから100段とする旧表示を変更。画面に見える段数と使用中の最下段＋3の多い方。パネル・行高に追従し空き行のためだけのスクロールをなくす。下端で仮行を足して移動可能。既存の100段目での編集・保存・再読込を引き続き検証。スクロール試験にはスクロールが必要な下方の帯を用意。独立レビューと2解像度。保存番号の上限は変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layers.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_edge_scroll.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_visible_layers.gd
allow: prototypes/09_strategy/tests/check_issue_1461_initial_timeline_layers.gd
allow: prototypes/09_strategy/tests/editor_issue_1642_layer_scrollbar.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_scroll.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_drag_scale.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_view_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_frame_range.gd
allow: docs/codex/reports/images/issue-1645-visible-layers.png
allow: docs/codex/reports/2026-12-13_ISSUE-1645-visible-layers.md
```
