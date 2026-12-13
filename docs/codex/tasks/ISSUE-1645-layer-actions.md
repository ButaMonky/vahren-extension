# #1645 編集メニューのレイヤー操作

#1563 第1段階。3f833f74。実機2.1.21a採取済みの7項目のうち既存操作のあるロック、表示2種、挿入、削除を接続。改名を維持。複製の内部処理追加は行わない。ロックによる選択解除後も同じ段だけ解除可能にする。別の選択や場面に持ち越さない。2解像度で描画と操作を確認し独立レビューと範囲検査を実施。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_actions.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-actions.md
allow: docs/codex/reports/images/issue-1645-layer-actions.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
```
