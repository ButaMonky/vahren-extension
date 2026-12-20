# ISSUE-1643 リンク中の曲線に257点目を作らない

時間制御グラフの制御点追加を、リンク中も現在の検査と同じ両端込み256点で打ち止めにする。追加の右クリック項目と実行入口だけを修正し、表示されたままの古いメニューも実行時に再判定する。

リンク中の通常入力で255→256は成功し、256からの追加は中間点・リンクX/Y・独立Z・別帯・選択・時刻・曲線値と取っ手・履歴を変えない。削除後は追加可能で、成功した編集のUndo/Redoは維持する。非リンクの既存上限と操作は変えない。形式、既存の257点データの変換、タイムラインの中間点編集、リンク設定の切替、配備は対象外。

管理記録 #1643 comment-7882134055 / #228 comment-7882134219。起点 614ddd81621ae053a53de8e7d7e1c6762b953ecb。枝 dot/1643-linked-curve-point-cap。

```scope
allow: docs/codex/tasks/ISSUE-1643-linked-curve-point-cap.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_detail_panel.gd
allow: prototypes/09_strategy/tests/editor_issue_1643_linked_curve_point_cap.gd
```
