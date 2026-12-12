# #1631 カットシーンの独立ウィンドウ
Codex e2dddc85。親 #1563。#1626 実機調査のウィンドウを分離、ウィンドウを統合、閉じると表示メニューを3パネルに適用。タブから分離したら統合は別枠。入力と台本の保持、別窓の移動とサイズ、親の非表示時の連動を無音隔離画面で確認。名前付き配置は別作業。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/tests/editor_issue_1631_panel_windows.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1631-panel-windows.md
```
