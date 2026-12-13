# #1645 レイヤー名のクリックとドラッグ
Codex wave1226/vahren-extension、#1563 第1段階。#1642 見出しからの継続。実機2.1.21aで段名を離したときの表示切替、押したまま段の入れ替えを実測。Altで他段を切り替え、Ctrlの全選択を維持。編集中の表示、移動確定、取消を試験し、既存の帯選択試験は変更後の入力方法で検証する。C++と保存形式の変更なし。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_gesture.gd
allow: docs/codex/reports/images/issue-1645-layer-gesture.png
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-gesture.md
allow: prototypes/09_strategy/tests/editor_cutscene_layer_rows.gd
allow: prototypes/09_strategy/tests/editor_cutscene_key_tools.gd
allow: prototypes/09_strategy/tests/editor_issue_1158_group_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1614_band_clipboard.gd
allow: prototypes/09_strategy/tests/editor_issue_1621_band_groups.gd
```
