# #1642 #1643 設定見出しの小ボタンとアンカー操作ロック
#1563 第1段階。実機2.1.21aの24px見出し、折り畳み、アイコン配置を再現。既存の直接操作枠を持つ帯で見出しの鍵と編集メニューを連動し、作品の値・帯ロックと分ける。未確認の処理は無効のまま。数値変更、選択切替、上下の折り畳み、2解像度での描画を試験する。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_heading_icon.gd
allow: prototypes/09_strategy/tests/editor_issue_1643_anchor_lock.gd
allow: prototypes/09_strategy/tests/editor_issue_1640_object_inspector.gd
allow: docs/codex/reports/images/issue-1642-inspector-heading.png
allow: docs/codex/reports/2026-12-13_ISSUE-1642-inspector-heading.md
```
