# ISSUE-493 地形グラデーションの曲線の掴める点を示す

管理: #493 comment-7883283648 / #228 comment-7883283933。
通常の「地形→グラデーション→曲線」の編集点だけ、既存曲線部品の移動・掴み中カーソルを有効にする。空白や範囲外、従来のドラッグ結果、実際に塗る前の地図と履歴は変えない。共有曲線の既定、縦断パス、高さや他の画面、現用保存は対象外。
1920×1080と1366×768のWindows実画面で検査する。

```scope
allow: prototypes/09_strategy/scripts/editor/terrain_paint_options.gd
allow: prototypes/09_strategy/tests/editor_issue_493_terrain_gradient_cursor.gd
```
