# #1635 シーン複製窓
第1段階 wave1226 6042ad3a。実機の名前のみの複製窓、確定・取消、元の直後で開く挙動、位置とラベル保持、同名と独立編集を確認。上部メニューで作成・複製・改名・設定へ接続し、右クリックと共用。シーンリストを押している間の複製も確認。参照コピー、出力や新しい描画形式は対象外。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_heading.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_navigation.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_rename.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_scene_duplicate.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1635-scene-duplicate.md
allow: docs/codex/reports/images/issue-1635-scene-duplicate.png
```
