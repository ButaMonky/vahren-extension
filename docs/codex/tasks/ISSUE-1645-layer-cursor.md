# #1645 カーソルのある段の操作

#1563 第1段階。80035547。AviUtl2 2.1.21aで実測。空白を左クリックした段を強調し、選択帯は保持する。編集のレイヤー操作がその段を参照し、空き段または帯のない時間を選んでも段全体を複製できる。別の帯を選び直したら追従。取消とやり直し、2解像度の実画面、独立レビュー、範囲検査。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_cursor.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-cursor.md
allow: docs/codex/reports/images/issue-1645-layer-cursor.png
```
