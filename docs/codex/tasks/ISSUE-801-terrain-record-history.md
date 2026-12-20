# #801 地形記録の取消で元の編集履歴を残す

#2626 の記録帯表示と独立。地形変化を仮に描く間だけ履歴を別にし、取消で以前の Undo/Redo と台本を保持する。確定時は仮編集の履歴を破棄し、台本変更のみを既存の一操作として登録する。両方の履歴は既存の容量設定を尊重し、元の履歴を仮編集で追い出さない。保存、表示、他機能、実素材は対象外。
#801 コメント7882029886、#228 コメント7882030213。

```scope
allow: prototypes/09_strategy/scripts/editor/history.gd
allow: prototypes/09_strategy/scripts/editor/tool_gimmick.gd
allow: prototypes/09_strategy/tests/editor_a01_gimmick_rehearsal.gd
allow: docs/codex/reports/2026-12-20_ISSUE-801-terrain-record-history.md
```
