# #1182 同名の参照候補を見分ける
起点9f8d3bfd、親 #1563、#1576 に依存。Claude #1567 の5a22e3b7を参考にする。作者指定B。候補の表示が重なる場合だけイベントIDと場面IDを付ける。秒数は候補にマウスを置いて確認。設定・選び直し・保存と再読込を照合。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_composition.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1182_same_name_refs.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1182-same-name-refs.md
```
