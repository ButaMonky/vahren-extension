# #1645 レイヤー編集目盛りのフレーム範囲選択
#1563 第1段階、ba70995d。AviUtl2 2.1.21a同梱説明書115～116行とstyle.confのFrameRangeSelect/Outsideを参照。Shiftで表示フレームを移動して範囲を作り、上部表示をダブルクリックで解除。マウスと既存のフレーム移動キーに接続し独立した表示状態として扱う。作品・履歴と分離、キー選択や目印を維持。2解像度、独立レビュー。実機未照合点を記録。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_frame_range.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_frame_range.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-frame-range.md
allow: docs/codex/reports/images/issue-1645-frame-range.png
```
