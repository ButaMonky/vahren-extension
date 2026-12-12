# #1616 タイムラインの帯の切り取り、削除、複製
Codex e19ec1bf。#1563 AviUtl2 2.1.21a 編集メニュー 40232、40235、40236。Ctrl+X と Delete は選んだ帯をまとめて取り除く。Ctrl+D は複写内容を上書きせず組の直後に複製。1回の取り消し・やり直し、参照保護とキー編集の共存を確認する。UI追加やゲーム側変更なし。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_clipboard.gd
allow: prototypes/09_strategy/tests/editor_issue_1616_band_commands.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1616-band-commands.md
```
