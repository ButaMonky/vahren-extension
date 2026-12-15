# #1645 分割後に段を分けて端を伸ばす
第1段階 wave1226 0f7771e2。実機で元の帯を分割し片方を別の段へ移した後、左右の端を伸ばして重なる位置を確認。通常ドラッグの案内・確定と履歴を合わせる。連動する端も検査し、同段衝突、共通土台、数値欄、Shift平行移動の制約は維持。再生IDは #2200 の処理を共用。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_split_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_split_resize.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-split-resize.md
allow: docs/codex/reports/images/issue-1645-split-resize.png
```
