# #1623 同じ組で揃う端の連動トリミング
Codex 3ab5d60c。#1563。AviUtl2 2.1.21a 同梱説明書のレイヤー編集。帯の左端または右端をドラッグすると、同じ組でその側の時刻が一致する帯も合わせる。異なる側は維持。隣接帯、キー、鍵を考慮しガイドと確定を一致させる。Escと一度のUndo/Redo、単独帯を検証。設定欄や再生の変更は含まない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_groups.gd
allow: prototypes/09_strategy/tests/editor_issue_1623_group_trim.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1623-group-trim.md
```
