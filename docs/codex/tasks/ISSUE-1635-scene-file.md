# #1635 シーン単体のファイル操作
第1段階 wave1226 3f97928e。シーン一覧・時間軸の既存メニューから作成と保存の選択窓を開き、シーン一覧へのファイルドロップでも追加。独立窓でも確認。既存プリセットの単体入出力を共用し開発版専用 .vscene を使う。作品セーブ、AviUtl2ファイルの互換対応、素材同梱は対象外。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_heading.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_navigation.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_preset.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_file.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_scene_file.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1635-scene-file.md
allow: docs/codex/reports/images/issue-1635-scene-file.png
```
