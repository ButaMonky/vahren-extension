# ISSUE-797 制作画面から地図の新規操作へ誤進入しない

管理: #797 comment-7883045014 / #228 comment-7883045323。
地形・物の制作で、上部の地図共通帯から「新規地図」に入らない。専用の新規・保存、地図タブと通常モードの地図操作、既存の下部状態帯、ショートカットは維持する。
通常画面をWindows二幅で確認する。地図の保存仕様や元素材に変更を加えない。

```scope
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/tests/editor_issue_797_maker_map_bar.gd
```
