# ISSUE-1502 演出タイムラインの基本ショートカット

担当 Codex。基準 `5bf49fef`、枝 `codex/1502-cutscene-shortcuts`。関連 #1160、#1487、#228。

- AviUtl2 の基本キーのうち S、P、Shift+P、左右、Home・End、Ctrl+Space を演出タイムラインの既存操作につなぐ。
- P は選択中の項目に追加し、Shift+P は選択中のキー、選択がなければ再生位置にある同じ項目のキーを消す。鍵付きの帯・編集中の文字欄・ドラッグ中は変更しない。
- Page Up/Down、Space、Ctrl+上下と既存の履歴を保つ。キーを変更する画面、映像出力、オブジェクトの複数選択は別件。
- 既存の操作ヒントと編集経路を使い、通常入力での位置・データ・履歴を確認する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_cutscene_toolbar.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1502-cutscene-shortcuts.md
```
