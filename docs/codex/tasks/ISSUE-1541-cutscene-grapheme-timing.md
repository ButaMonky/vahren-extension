# ISSUE-1541　文字送りとクリック待ちの文字境界を揃える

- 担当 Codex。起点 `028dae01`、枝 `codex/cutscene-grapheme-timing`。親 #47・#1160。
- 結合濁点や結合絵文字で、既存描画と同じGodotの文字境界を文字送りの時計、短縮計算、本文内のクリック待ちにも使用する。文字列とタグの書式は維持する。
- 一文字の途中にタグがあるときは、その文字を表示できる境界まで分割せず、意図した待ちをそのまま保持する。本文ごとの解析結果を有限に再利用する。
- 専用試験で通常文字、結合文字、クリック待ちと秒待ち、実際の演出フレームを照合する。既存の時計・入れ子・保存再開の関連試験も確認する。作者の画面・操作は現行仕様。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_message.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_clock.gd
allow: prototypes/09_strategy/scripts/gimmick_view.gd
allow: prototypes/09_strategy/tests/check_issue_1541_grapheme_timing.gd
allow: prototypes/09_strategy/tests/check_issue_1541_grapheme_timing.gd.uid
allow: prototypes/09_strategy/tests/check_issue_1541_battle_text_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1541_battle_text_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1541-cutscene-grapheme-timing.md
```
