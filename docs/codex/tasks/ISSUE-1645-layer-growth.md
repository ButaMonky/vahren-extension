# #1645 挿入・移動でレイヤーを自動拡張
第1段階。5dc17a41。実機の挿入・複製で100段超を確認。手動の挿入・下移動・追加もドラッグ同様に使用段数を越えて編集可能にする。空き段は従来どおり。最大行高48pxで整数画素を表現可能な範囲へ拡張し、最終段の保護は維持。旧100段で拒否する試験を実際の最終段に移し、100段超の回帰試験を追加。名前・鍵・取消・画面確認、独立レビュー、範囲検査、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_layers.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_growth.gd
allow: prototypes/09_strategy/tests/editor_cutscene_layers_edge.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_names.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-layer-growth.md
allow: docs/codex/reports/images/issue-1645-layer-growth.png
```
