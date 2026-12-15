# #1645 空白メニューの外枠と子の位置
第1段階、wave1226、起点 e17c3ce5。実機画像7a7be33aの空白→メディア追加→オブジェクト制御を基準に無効色・選択背景・外枠・右開きの横位置を照合。画面端での反転、既存寸法と操作を保つ。項目の接続状態は変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_popup_style.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_blank_spacing.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-blank-popup.md
allow: docs/codex/reports/images/issue-1645-blank-popup.png
```
