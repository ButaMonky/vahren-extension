# #1636 マークリストとレイヤー設定
Codex、wave1226/vahren-extension。#1563 工程1B。#1655 の設定欄を引き継ぎ、実機 2.1.21a の one-40415、one-40418、右クリック記録を基準に、左のマークリストと下のレイヤー設定を配置。目印の追加と移動、設定対象の追従、鍵、表示の開閉を既存操作に接続。描画・音声の段ごとの補正はUIだけで、再生・保存の内部処理は変更しない。隔離無音で実画面を確認する。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_panel.gd
allow: prototypes/09_strategy/tests/editor_issue_1636_marker_layer.gd
allow: docs/codex/reports/images/issue-1636-marker-layer.png
allow: docs/codex/reports/2026-12-13_ISSUE-1636-marker-layer.md
```
