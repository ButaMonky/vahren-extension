# #1645 帯の名前と波形表示

#1563 第1段階。開始99ab9cc8。実機採取済みの空白・時間目盛・横倍率にあるオプション3件を共通化。波形を絶対値表示、波形表示中の音声名を隠す、横スクロール時の帯名追従。初期は3件ともオフ。表示変更で作品・履歴は変えない。2解像度の実描画、独立レビュー、範囲検査。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_display.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-band-display.md
allow: docs/codex/reports/images/issue-1645-band-display.png
```
