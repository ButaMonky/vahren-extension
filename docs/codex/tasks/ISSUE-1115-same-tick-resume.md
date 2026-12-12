# ISSUE-1115 同じ戦闘刻みに成立するイベントの順序とF5再開

- 担当 Codex。起点 `8269d3c9`、枝 `codex/1115-same-tick-resume`。関連 #1160・#1169、先行 #1153 の報告と b28c005c の一時診断。
- 作者画面で部隊の解除・待機を追加、保存・再読込・書き出し。二つの会話、橋の崩落、戦略への合図、増援、戦闘を止めない手前やられと組み合わせた合戦を作る。
- 同じ刻みの最初のクリック待ちで実F5。別の起動で通常タイトルから同じ枠を開き、送りとスキップの両方で会話順、刻み、待機、橋、合図、増援隊と手前やられを照合。会話と世界の変更を重複させず、元の保存バイトを保つ。
- 既存の作者・戦闘・セーブ入口を用いる。試験を隔離プロフィールで動かし、専用受入と報告書の範囲で記録する。

```scope
allow: prototypes/09_strategy/tests/check_issue_1115_same_tick_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1115_same_tick_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1115-same-tick-resume.md
```
