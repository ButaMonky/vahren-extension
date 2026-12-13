# #1645 子シーンを同じ編集画面で開く
#1563 第1段階、起点08c227f5。実機のdisplay.scene切替に合わせ、埋め込み帯のAltダブルクリックとシーンリストから同じパネル内で親子を切替。一覧で親を選び戻る。親子の時刻、選択、履歴を分離。親の作品に子の編集を反映し親に戻るとまとめて取り消せるようにする。従来の設定欄から開く編集窓と外部参照は変更しない。2解像度、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_navigation.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_open_child.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_panel_lists.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-inline-scene.md
allow: docs/codex/reports/images/issue-1645-inline-scene.png
```
