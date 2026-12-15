# #1645 Ctrl選択中の端操作
第1段階、wave1226 f47c33c2。AviUtl2 2.1.21aでCtrl選択順・異なる段と同じ段・選択外からの押下を調査。最初の選択帯を基準に各端をそろえ、Shiftでは長さを保つ。通常の隣接移動を混ぜず同段衝突、ロック、中間点、素材、取り消しを確認。保存形式・C++の変更なし。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_selected_edges.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_selected_edges.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-selected-edges.md
allow: docs/codex/reports/images/issue-1645-selected-edges.png
```
