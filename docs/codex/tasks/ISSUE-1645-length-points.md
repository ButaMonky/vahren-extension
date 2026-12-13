# #1645 帯の長さに合わせて中間点を移動
#1563 第1段階 起点b307d3c8。[実機比較](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7678081669) と追加実測（2.1.21a、30・60fps）。オブジェクトの長さ変更では開始から最終表示コマまでの距離に比例させ、先頭から順に1コマ以上離す。密集時は終端も押し出す。隣接帯・キーによる長さの制約、分割元、複数選択、取消・再実行を確認。区間変更とドラッグの挙動は変更しない。2解像度、関連試験、独立レビュー、範囲、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_length_dialog.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_points.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_length_points.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-length-points.md
allow: docs/codex/reports/images/issue-1645-length-points.png
allow: prototypes/09_strategy/tests/editor_issue_1645_interval_length.gd
```
