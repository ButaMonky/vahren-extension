# ISSUE-1155：立ち絵の編集を閉じるときの空選択を扱う

対象 #1155・元 prototypes-02-09（52a4fd6061b4d5252847fdb45399d0a10ea1a987）、作業枝 codex/issue-1155-empty-motion-selection。所有者が限定範囲を承認済み。

空選択では動き編集ボタンだけを非表示・無効にし、帯の開始・終了を参照しない。他の下見用ガイド更新を続ける。有効なJSON帯の従来の表示、帯内・外・終了境界を守る。保存形式・地図・素材・他の試験を変更しない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_cutscene_close_empty_selection.gd
allow: docs/codex/reports/2026-12-09_issue-1155.md
```

確認：枠幅変更（巻き戻し有無）、マスクPNGの確定・取消、無変更の戻る対照を確認。保存後の厳格再読込と他立ち絵の不変、有効JSONの動き編集ボタンの再表示・帯内外・終了境界を確認。本線と候補で同一の新規回帰試験を実行。既存の枠・動き編集試験は変更せず事前結果と区別する。
