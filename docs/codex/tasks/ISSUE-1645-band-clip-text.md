# #1645 帯の端で名前を切り抜く
第1段階。1b4a804e。AviUtl2 2.1.21aで測定した画像ファイルの文字を、1文字に満たない右端も収まる範囲まで描画。隣の帯と段名にはみ出さず、名前の追従設定を維持。複数解像度と実画面、独立レビュー、範囲検査とCI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_text.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_clip_text.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-band-clip-text.md
allow: docs/codex/reports/images/issue-1645-band-clip-text.png
```
