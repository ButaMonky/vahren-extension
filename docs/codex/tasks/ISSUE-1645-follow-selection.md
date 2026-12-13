# #1645 選択オブジェクトの追従
#1563 第1段階。起点c12dfd5c。実機2.1.21aの表示フレーム移動を再現。空白でフォーカスを維持し、同じ段の次の帯に入った時に切り替える。段カーソルを維持。オプションで無効化。履歴・帯編集の内部的な再描画と分ける。独立レビュー、2解像度、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_selection.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_frame_range.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_row.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_seek_dialog.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_follow_selection.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-follow-selection.md
allow: docs/codex/reports/images/issue-1645-follow-selection.png
```
