# #1645 カスタムフレーム移動とキー設定
第1段階 #1563 99734995。[AviUtl2実測](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7678400849)に合わせて共通操作の設定にA〜Dの移動量（秒・f）を置く。メニューとPageUp/Downで同じAを使い、左右は1コマ。割り当ての変更、分離窓、既定値、設定再読込、取消、2解像度を確認。独立レビューと範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_shortcuts.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_frame_range.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_common_ops.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_common_ops_dialog.gd
allow: prototypes/09_strategy/tests/editor_issue_1563_common_ops.gd
allow: prototypes/09_strategy/tests/editor_issue_1563_shortcut_settings.gd
allow: prototypes/09_strategy/tests/editor_cutscene_toolbar.gd
allow: prototypes/09_strategy/tests/editor_issue_1631_panel_windows.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_custom_frame.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-custom-frame.md
allow: docs/codex/reports/images/issue-1645-custom-frame.png
```
