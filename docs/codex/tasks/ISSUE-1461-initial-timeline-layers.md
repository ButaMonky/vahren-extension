# ISSUE-1461 新規の演出で最初から100段を使う

- 担当 Codex。起点 `b38859fe`、枝 `codex/1461-default-timeline-layers`。親 #47・#1160、先行 #1295・#1437。
- 新規または帯の少ない演出のタイムラインに、少なくとも100の段を並べる。空の段は表示だけの行にし、保存データへ帯を追加しない。
- 通常のイベント編集でスクロールして100段目の追加メニューを開き、帯の追加・下見・Undo/Redo・保存・再読込を確認する。100段を超える既存作品、レイヤーの描画範囲、ドロップ後の帯順を引き続き確認する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_layers.gd
allow: prototypes/09_strategy/tests/check_issue_1461_initial_timeline_layers.gd
allow: prototypes/09_strategy/tests/check_issue_1461_initial_timeline_layers.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1461-initial-timeline-layers.md
```
