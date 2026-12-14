# #1635 シーンリストの行ドラッグ
第1段階 wave1226 6604647f。実機2.1.21aの行寸法・左ドラッグでの並べ替え・右ドラッグでの送りを比較。Rootと埋め込み帯は移動せず、独立シーンだけを対象とする。無音の実描画と関連試験で確認。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_navigation.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_scene_order.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1635-scene-order.md
allow: docs/codex/reports/images/issue-1635-scene-order.png
```
