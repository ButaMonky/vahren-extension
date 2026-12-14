# #1645 編集メニューで選択中の複数の帯に中間点を置く

第1段階。cdfafa63。AviUtl2 2.1.21a 実機で全選択後、22コマ目（0始まり）を含む3本だけに追加・削除。焦点が範囲外の4本目でも同じ。選択を保ち、1回の取消で戻す。既存の単体・両端の判定を維持。設定欄・右クリックの座標操作は別途。非表示無音の関連試験と実描画、独立レビュー、CIで確認。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_points.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_multi_points.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-multi-points.md
allow: docs/codex/reports/images/issue-1645-multi-points.png
```
