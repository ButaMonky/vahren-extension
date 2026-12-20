# #656 区域名を変更しても台本の部隊指示を保つ

既存の区域名変更メタ編集で、同一地図のギミック台本の型付き目的地 `track.area` が旧名と完全一致する場合だけ追従させる。行軍 `person_march` は実害確認済み。到着 `person_arrival` と区域技 `person_skill_area` は同じ通常戦闘経路の赤緑を満たすことを条件にする。元の型と実行、矩形、別区域、別地図、型外、Lua、既存 `trigger.area` 対応、削除を変えない。旧セーブ・現用環境は扱わない。

確認：作者の通常操作・通常書き出しとUndo/Redo、同梱ネイティブDLLの通常戦闘で発令時刻、出現や設置座標を照合。別区域・別地図・不正型/型外は維持。

登録: #656 comment-7882741230 / #228 comment-7882741565。

```scope
allow: prototypes/09_strategy/scripts/editor/tool_area.gd
allow: prototypes/09_strategy/tests/editor_issue_656_area_order_rename.gd
allow: docs/codex/reports/2026-12-20_ISSUE-656-area-rename-person-orders.md
```
