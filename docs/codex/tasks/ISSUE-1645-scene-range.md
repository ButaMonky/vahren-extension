# #1645 シーンを切り替えてもフレーム範囲を維持
#1563 第1段階 0915e415。Dot報告7679945704。実機の親子別の範囲保持をシーン一覧・帯からの切替で再現。履歴と作品に混ぜず、削除や編集終了時に破棄。2解像度、独立レビュー、範囲、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_navigation.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_open_child.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-scene-range.md
allow: docs/codex/reports/images/issue-1645-scene-range.png
```
