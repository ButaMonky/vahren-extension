# #1645 隙間なく並んだ帯の境界操作

#1563 第1段階。開始df1ad485。実機の開始終了点移動時に隣接オブジェクトを移動は既定オン。同じ段で端が接するとき、両方の外側を保ったまま境界を変える。オフはつかんだ側のみ。実機メニューと公開操作例に基づく。押した側を区別し、連動中の描画・吸着・グループ・鍵・取り消しに対応。2解像度、独立レビュー、範囲検査。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_shared_edge.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_shared_edge.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-shared-edge.md
allow: docs/codex/reports/images/issue-1645-shared-edge.png
```
