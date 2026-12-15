# #1635 シーン削除操作
第1段階 wave1226 0c59a6a3。実機の行押下Delete、上部編集・一覧－・右メニューからの削除、確認窓と既定ボタン、削除後の選択を再現。Root削除不可。既存の取り消し機能を維持。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_heading.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_navigation.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_scene_create.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_scene_delete.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1635-scene-delete.md
allow: docs/codex/reports/images/issue-1635-scene-delete.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_delete.gd
```
