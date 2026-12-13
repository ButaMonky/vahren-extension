# #1645 #1646 レイヤーロックとプレビュー編集の連動
#1563 第1段階 1e4447eb。Dot比較、2.1.21a 実機メニューと付属説明書、設定 LockLayerObjectAnchor、提供解析資料の条件を照合。既定オン。オフのときだけロックされた段の物もプレビュー操作枠で操作できるようにする。段のロック・個別アンカーのロック・非表示は保護する。メニューからの切替、直接操作、取消、描画、関連試験・独立レビュー・範囲検査・CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_geometry.gd
allow: prototypes/09_strategy/tests/editor_cutscene_object_guide.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_preview_lock.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-preview-lock.md
allow: docs/codex/reports/images/issue-1645-preview-lock.png
```
