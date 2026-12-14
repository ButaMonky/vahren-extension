# #1645 同段で間の帯を避ける
第1段階。314cbf56。2.1.21aで実測した同段のCtrl複数選択の移動範囲を再現。無移動、別段、複写、素材配置の既存処理と区別。入力・描画、独立レビュー、範囲検査とCI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_drag_gap.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-drag-gap.md
allow: docs/codex/reports/images/issue-1645-drag-gap.png
```
