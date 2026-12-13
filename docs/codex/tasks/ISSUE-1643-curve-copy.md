# #1643 #1642 時間制御設定のコピーと貼り付け
#1563 第1段階、e4b623e2。AviUtl2 2.1.21a 同梱説明書293行と時間制御編集.json。右クリックから選択項目の時間制御区間全体をまとめてコピー、別の項目に適用。時刻や座標・通常移動の区間を変更しない。現行モデルで時間制御の区間数が一致しない場合は無効とし理由を表示。再生位置維持、履歴、対象変更、2解像度、関連試験、独立レビュー。区間数の異なる貼り付けと任意制御点モデルは別作業。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_detail_panel.gd
allow: prototypes/09_strategy/tests/editor_issue_1643_curve_copy.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1643-curve-copy.md
allow: docs/codex/reports/images/issue-1643-curve-copy.png
```
