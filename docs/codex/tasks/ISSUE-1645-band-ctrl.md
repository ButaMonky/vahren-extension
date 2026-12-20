# #1645 帯の右クリック時のCtrl

第1段階 #1563。実機の重なった別段の図形2本を明示選択。通常右クリックは明示選択を解除し押した帯・組が対象。キャンセルで元の設定対象を維持。Ctrl右クリックは選択外でも選択中の2本を複製。整列は選択内の押した帯を優先。名前・中間点は複数対象で無効。通常の組操作、上部編集とドラッグを維持。右ボタンを押す時と離す時の違いも実測。
試験は入力から複製・分割・削除、取消、施錠、選択内外の表示を確認。実機との比較画像と独立レビューを残す。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_view_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_ctrl.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_state.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_context_split.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_context_points.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_alignment_reference.gd
allow: docs/codex/reports/images/issue-1645-band-ctrl.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-band-ctrl.md
```
