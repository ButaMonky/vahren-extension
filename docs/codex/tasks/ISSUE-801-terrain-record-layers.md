# #801 地形記録の仮セルをレイヤー再合成に残さない

取消・決定後に通常の表示切替で仮セルが復活する問題を、地形記録中のレイヤー状態の分離に限定して直す。取消は基礎地形と台本、決定は基礎地形を戻して台本だけを確定する。以前のレイヤー参照、通常表示、履歴を保つ。既存の履歴使用量・上限との開始時照合を行い、予算を超えるコピーは開始しない。記録中は作業コピーの見積を予約し、退避履歴・仮履歴との合計を上限に含める。既存pendingとグループの参照は終了時に戻す。保存・素材・配備は対象外。
#801 comment-7882117284、#228 comment-7882122375。先行 #2627 の履歴変更を再実装しない。予約の追加承認は #801 comment-7882181277 / #228 comment-7882181561。

```scope
allow: prototypes/09_strategy/scripts/editor/history.gd
allow: prototypes/09_strategy/scripts/editor/layer_stack.gd
allow: prototypes/09_strategy/scripts/editor/tool_gimmick.gd
allow: prototypes/09_strategy/tests/editor_a01_gimmick_rehearsal.gd
allow: docs/codex/reports/2026-12-20_ISSUE-801-terrain-record-layers.md
```
