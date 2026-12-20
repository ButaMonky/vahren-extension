# #1645 レイヤー編集から画面効果を追加
第1段階 #1563。起点c87cc672、codex/1645-screen-effects。実機2.1.21aの保存・実寸比較1642/画面効果確認2257・索引を参照。部分フィルタ、走査線、周辺ボケ光量の追加、帯名、案内、設定と履歴を照合。既存の画面効果の描画やゲーム処理は変更しない。無音隔離2解像度、関連試験と独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_screen_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_timeline_hint.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_screen_effects.gd
allow: docs/codex/reports/images/issue-1645-screen-effects*.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-screen-effects.md
```
