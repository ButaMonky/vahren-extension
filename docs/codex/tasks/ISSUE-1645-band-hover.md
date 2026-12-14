# #1645 帯にマウスを乗せたときの強調表示
第1段階。4a4224c5。AviUtl2 2.1.21a の実機記録でホバー枠の内外、角、選択破線との重なりを確認。段名・横罫線を守る。移動中は強調しない。入力描画試験、独立レビュー、範囲検査とCI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_outline.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_hover.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-band-hover.md
allow: docs/codex/reports/images/issue-1645-band-hover.png
```
