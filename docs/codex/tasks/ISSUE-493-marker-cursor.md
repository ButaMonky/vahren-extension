# ISSUE-493 目印の移動カーソル

管理: #493 comment-7883366017 / #228 comment-7883366338。
編集可能なメモ・クリック待ちの目印に乗せた時、移動のカーソルを出す。既存の目印ドラッグ中は掴む手を維持。空白、シーク、固定した目印、テンポ、帯と段のカーソルは維持する。目印の選択・移動・履歴・取消・拒否、描画、作品保存を変更しない。
隔離Windows二幅で通常の合法な移動と対照を照合し、公開は管理順の承認後に行う。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_493_marker_cursor.gd
```
