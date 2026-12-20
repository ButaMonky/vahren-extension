# ISSUE-493 戦略地図の拠点のポインター

管理承認: #493 comment-7882574580 / #228 comment-7882574873。
通常の選択モードで拠点に乗せると移動、拠点を掴んでいる間は掴む手にする。既存の拠点ヒットを再利用する。
空白、道路、撤退、追加の各モード、地図の座標、登録、Undo/Redo、保存、カメラ下見は変えない。

```scope
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/tests/check_strategy_map_editor.gd
```
