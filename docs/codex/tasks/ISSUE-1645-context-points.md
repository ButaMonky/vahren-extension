# #1645 帯の右クリックで中間点を追加・削除

第1段階。73f059c4。AviUtl2 2.1.21a の提供資料で帯メニューの項目から有効判定と実行を追跡。右クリックした帯だけに追加。指定コマを含む区間以降の空きに収め、始点・終点・既存点に重ねない。削除はクリック位置の左右8pxに含まれる最寄りの中間点。編集メニューと設定欄の挙動は維持する。非表示無音で大小2画面と関連試験を確認し、独立レビューとCIを通す。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_points.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_context_points.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-context-points.md
allow: docs/codex/reports/images/issue-1645-context-points.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_points.gd
```
