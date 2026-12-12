# ISSUE-1508 区域条件の発動待ちを戦闘F5から再開する

担当 Codex。起点 `86200976`、枝 `codex/1508-area-delay-resume`。親 #801、#1160。関連 #228、先行 #1457・#1418。

- 区域の4人条件は既存の作者画面で関数例を挿入して作り、0.5秒の待ちと雨・戦果への合図を持つ同じ地図を使う。
- 3人で不発、4人が入った次の判定で発動予約、合図も雨もない待ちの途中で実F5を入れる。移設先の登録ゲームを別プロセスの通常タイトルから開き、発動時刻と残り時間を確認する。
- 雨・合図が一度だけ出て、通常戦闘の時間切れと章の結末が無保存の対照と一致することを確認する。画面構成は変更しない。
- 受入で再現した初期表示のみ修正する。再開時に発動前の雨・雪の粒子を生成しても、時刻を評価する初回更新まで放出させない。

```scope
allow: prototypes/09_strategy/scripts/gimmick_view.gd
allow: prototypes/09_strategy/tests/check_issue_801_area_battle_branch.gd
allow: prototypes/09_strategy/tests/check_issue_801_area_delay_resume.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1508-area-delay-resume.md
```
