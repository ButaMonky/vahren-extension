# #1645 制御帯と対象レイヤー範囲の表示
第1段階。0d262223。2.1.21aの実機画像と設定に合わせオブジェクト制御の帯とその下の時間・段範囲を描画。重なり、ホバー、縦横スクロールと帯の前後関係を描画試験、独立レビュー、範囲検査とCI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_control_ranges.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_control_ranges.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-control-ranges.md
allow: docs/codex/reports/images/issue-1645-control-ranges.png
```
