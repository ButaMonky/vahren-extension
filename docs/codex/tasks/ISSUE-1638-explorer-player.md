# #1638 メディアエクスプローラーとシーン再生
Codex wave1226/vahren-extension、#1563 工程1D。実機2.1.21aの explorers、one-40411 とメニュー記録を基準に、4つのフォルダ表示から既存の取り込みに接続する。シーン再生は別の表示面と再生バーで既存の下見を利用する。表示、別窓、素材選択と再生位置を隔離画面で試験。動画出力や新たな再生エンジンは対象外。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_explorer_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_player_panel.gd
allow: prototypes/09_strategy/tests/editor_issue_1638_explorer_player.gd
allow: docs/codex/reports/images/issue-1638-explorer-player.png
allow: docs/codex/reports/2026-12-13_ISSUE-1638-explorer-player.md
```
