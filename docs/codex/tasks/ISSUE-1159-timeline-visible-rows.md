# ISSUE-1159 演出タイムラインの再描画を可視行に絞る

- 担当 Codex。起点 `a95da273`、枝 `codex/1159-timeline-visible-rows`。親 #47・#1160、関連 #859・#860・#1162。#1158の選択操作とは独立。
- タイムラインの縦スクロールで画面に交わる表示行と前後1行だけを描画する。展開した項目行を含める。縦のスクロールと表示領域の大きさが変わったら再描画する。
- 横の拡大・移動、ドラッグ位置、選択・キー・履歴、波形の解析を維持する。既存の行、色、ボタン、保存形式は変更しない。
- 作業範囲はタイムライン描画と回帰試験。無音・ウィンドウなしで検証し、計測が描画する行数か、実際の描画時間・画素かを明記する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/check_issue_1159_timeline_visible_rows.gd
allow: prototypes/09_strategy/tests/check_issue_1159_timeline_visible_rows.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1159-timeline-visible-rows.md
```
