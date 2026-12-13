# #1645 中間点のドラッグとフレーム境界
#1563 第1段階、起点729fd531。AviUtl2 2.1.21aの実機で帯上の中間点を左右と中央から操作し、移動開始・微調整・Shiftで動く側・端の制限を測る。実測に合わせてレイヤー編集の中間点を修正し、オブジェクト設定側は別の座標系を維持する。実画面と入力試験、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_points.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_point_frames.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-point-frames.md
allow: docs/codex/reports/images/issue-1645-point-frames.png
allow: docs/codex/reports/images/issue-1645-point-frames-native.png
```
