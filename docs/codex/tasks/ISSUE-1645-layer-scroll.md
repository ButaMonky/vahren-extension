# #1645 縦スクロールと目盛りの固定
Codex wave1226/vahren-extension、#1563 第1段階。実機2.1.21aで確認した右ドラッグによる段の縦スクロールと目盛り固定を実装。右クリックメニューは離した時点で判定し、既存試験も押す・離すに追従。目印・時刻・帯の入力と描画を実画面で確認。C++変更なし。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_scroll.gd
allow: docs/codex/reports/images/issue-1645-layer-scroll.png
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-scroll.md
allow: prototypes/09_strategy/tests/editor_cutscene_layer_rows.gd
allow: prototypes/09_strategy/tests/editor_issue_1554_key_drag_escape.gd
allow: prototypes/09_strategy/tests/editor_issue_1619_band_selection.gd
allow: prototypes/09_strategy/tests/editor_issue_1642_layer_header.gd
```
