# #1646 選択中のメディアをテンキーで調整
第1段階 #1563 起点fea2b0e9。[実機記録](https://github.com/ButaMonky/vahren-extension/issues/1646#issuecomment-7678669882)。固定値および移動の各値に同じ差分を与える。選択中の映像帯が持つ項目に限り上下左右、Z軸回転、拡大縮小。共通操作の設定で移動量・拡大量・回転量、ショートカット設定で割当を変更する。入力欄・ロック・別窓・履歴・2解像度、独立レビュー、範囲とCI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_shortcuts.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_common_ops.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_common_ops_dialog.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_media_keys.gd
allow: prototypes/09_strategy/tests/editor_issue_1646_media_keys.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1646-media-keys.md
allow: docs/codex/reports/images/issue-1646-media-keys.png
```
