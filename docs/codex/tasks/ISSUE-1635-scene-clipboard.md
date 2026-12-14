# #1635 シーン一覧の参照コピーと貼り付け
第1段階 wave1226 9ef4443f。実機の参照コピー、行押下中Ctrl+C/V、一覧右クリック、貼付位置、名前とラベル・マークを検証。複製と挿入処理を共有。作品切替時に参照を解除。システムのクリップボードは変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_heading.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_navigation.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_scene_clipboard.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1635-scene-clipboard.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
```
