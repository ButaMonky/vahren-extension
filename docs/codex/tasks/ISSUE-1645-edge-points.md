# #1645 帯の両端と中間点
#1563 第1段階。b78ac89c。実機2.1.21aで単独の端を動かすと中間点の絶対位置を維持。100～139の帯で中間点120なら開始最大119、終了最小121。通常の開始端移動では中間点の位置を補正し、両端のガイドと確定を一致。共有境界では全員の制限を守る。既存の中間点をつかんだShift連動は維持。関連試験、実画面と独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_points.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_edge_points.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-edge-points.md
allow: docs/codex/reports/images/issue-1645-edge-points.png
```
