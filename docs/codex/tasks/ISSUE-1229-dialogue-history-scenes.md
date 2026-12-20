# ISSUE-1229 同じイベントで通過した簡易会話の履歴

一回のイベント開始（同じ begin）内で、連続する簡易会話を実際に表示した順に履歴に残す。場面IDと行の識別子で同じ本文・別話者・同じ場面の再訪を区別し、未読・未選択の行を先に記録しない。枝を選んだ後の連続した簡易会話から合流先へ履歴を持ち越す。新イベント・再開・他種の演出・入れ子・履歴の再生・音量・通常の待ち・保存データは変更しない。

管理記録: #1229 comment-7881537100 / #228 comment-7881537238。起点 60605a9eb911cef9f9644be9a82b785f3296ce89。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/tests/acceptance/author_1229_dialogue_history_scenes.gd
allow: docs/codex/tasks/ISSUE-1229-dialogue-history-scenes.md
allow: docs/codex/reports/2026-12-20_ISSUE-1229-dialogue-history-scenes.md
```
