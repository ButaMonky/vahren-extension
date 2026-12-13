# #1645 右クリックと段カーソル

#1563 第1段階。64a4a845。導入版2.1.21aで実測。空き段と帯前後の余白を右クリックすると、選択帯と時刻を保ち段だけ変える。帯の上、段名、右ドラッグで移さない。追従設定、選択維持、レイヤー操作の対象と2解像度の実画面を検証。独立レビューと範囲検査。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_right_cursor.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-right-cursor.md
allow: docs/codex/reports/images/issue-1645-right-cursor.png
```
