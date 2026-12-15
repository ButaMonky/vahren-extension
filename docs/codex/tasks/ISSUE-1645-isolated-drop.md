# #1645 隔離窓での動画ドロップ位置
第1段階 #1563、34acec8a。OSのポインターを移動せず隔離描画で既存の素材試験を継承し、files_dropped の受け取りと動画の段・時間位置を確認。画面上の操作位置と取消を2解像度で検証。元試験・製品の判定と内部処理を変更しない。独立レビュー。
```scope
allow: prototypes/09_strategy/tests/editor_issue_1645_isolated_drop.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-isolated-drop.md
```
