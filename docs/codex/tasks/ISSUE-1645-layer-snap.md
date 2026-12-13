# #1645 レイヤー編集のスナップ設定

#1563 第1段階。開始0f4fc1be。実機2.1.21a採取の空白、目盛、横倍率の共通オプション。帯を動かすときの他の帯の端への吸着は初期オン、再生カーソルを動かすときは初期オフ。従来のShift目印・目盛とAlt一時解除を維持。移動対象の帯は候補から除き、表示倍率に応じて判定。画面2サイズ、独立レビュー、範囲検査。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_snap.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_snap.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-snap.md
allow: docs/codex/reports/images/issue-1645-layer-snap.png
```
