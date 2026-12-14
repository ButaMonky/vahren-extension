# #1635 シーンリストのラベル切替
第1段階 wave1226 6ca8e48d。実機2.1.21aのタイトル操作、全て表示、ラベルなし、階層ラベルを照合。表示中の行の切替と並べ替え、非表示のシーンの位置保持、独立窓での動作を確認。表示条件は編集用の状態としゲームのデータ形式には追加しない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_labels.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_navigation.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_scene_labels.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1635-scene-labels.md
allow: docs/codex/reports/images/issue-1635-scene-labels.png
```
