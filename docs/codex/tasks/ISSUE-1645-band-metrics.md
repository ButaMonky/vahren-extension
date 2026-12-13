# #1645 レイヤー名と帯名の縦位置、シーン帯の色境界
第1段階。dbd45a83。実機の標準段の画素と比較し、上下の文字位置と赤の境界を調整。段高の変更、実描画、独立レビュー、範囲検査とCI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_metrics.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-band-metrics.md
allow: docs/codex/reports/images/issue-1645-band-metrics.png
```
