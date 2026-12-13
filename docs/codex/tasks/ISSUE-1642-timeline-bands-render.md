# #1642 帯描画の試験範囲の補足
e7dcd714 の仕様に基づく同じ帯描画。実測で判明した既存の測定位置と描画関数の変更にも対応する。可視行の上限、発音・無音・途中開始、帯を越える描画の判定を維持。波形は半透明合成後の画素を検証。試験用の描画行計測を現行の段見出しで行う。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1642_timeline_bands.gd
allow: prototypes/09_strategy/tests/editor_cutscene_waveform.gd
allow: prototypes/09_strategy/tests/check_issue_1159_timeline_visible_rows.gd
allow: docs/codex/reports/images/issue-1642-timeline-bands.png
allow: docs/codex/reports/2026-12-13_ISSUE-1642-timeline-bands.md
```
