# #1645 ドラッグで縮めた帯を1コマ残す
第1段階 wave1226 fc76c495。実機344〜346で確認した1コマを単独・共有境界のガイドと確定値で維持する。既存のキー・中間点・1コマ未満の素材を壊さない。独立レビューと関連試験を実施。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_edge_minimum.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-edge-minimum.md
```
