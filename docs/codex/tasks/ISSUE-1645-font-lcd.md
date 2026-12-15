# #1645 レイヤー編集の文字
第1段階。wave1226 39283d56。AviUtl2 2.1.21a の文字と比較し、WindowsのYu Gothic UIのレイヤー編集専用書体でLCD描画を検証し採用。通常UIとゲーム内の字幕、代替書体は変更しない。途中で切れる文字と色を確認。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_ui_font.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_text.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_font_lcd.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-font-lcd.md
allow: docs/codex/reports/images/issue-1645-font-lcd.png
```
