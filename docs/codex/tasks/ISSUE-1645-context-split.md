# #1645 帯の右クリックから複数分割
第1段階。cc963555。AviUtl2 2.1.21a実機の選択状態と提供資料で確認した分割処理の共通性を基に、クリック位置または再生位置を使う。選択集合・主選択・グループ・取消を検証。未接続時の組の分割無効を有効に変更し境界での無効も確認。既存単独・S操作は維持。実機で直接選べなかった項目は区別し、実画面・独立レビュー・関連試験を記録。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_context_split.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-context-split.md
allow: docs/codex/reports/images/issue-1645-context-split.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_split.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_menu.gd
```
