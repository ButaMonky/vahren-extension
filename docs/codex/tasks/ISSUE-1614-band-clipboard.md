# #1614 タイムラインの帯の複写
Codex ce57e882。#1563 共通編集。Ctrl+C/Vで単独・複数の帯の相対配置と設定を保ち、再生位置を基準に複製する。衝突時はまとめて右へ避ける。キーのコピーを保ち、1回で取り消し・やり直しできる。ゲーム側は変更しない。
移動と貼付の素材時刻計算を共通化する。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_clipboard.gd
allow: prototypes/09_strategy/tests/editor_issue_1614_band_clipboard.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1614-band-clipboard.md
```
