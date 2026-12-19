# ISSUE-2532 ゼロ寸法に戻った効果の元画像再表示を止める

- 原作互換のうち、正寸から有効な縮小でゼロになった軸を持つ対象と、ゼロで始まって一度表示用の正寸を観測し、その後明示的にゼロへ戻る対象のみ。ゼロでの描画を止め、元画像に戻さない。初回ゼロ時の既存フォールバック、未指定寸法、使用者画像を従来どおりとする。
- 作画のみ。弾の寿命/ID、HP・接触、画像/透過率、正寸、通常・地面・加算の描画順を変えない。元素材・配備データ・旧セーブの変更なし。
- 受け入れ：初回ゼロ・正寸・戻ったゼロを同一IDで区別。弾消滅・ステージ切替・巻戻し・ID再利用は以前の正寸履歴を引き継がない。対象外のフォールバックを維持。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/tests/check_issue_2532_collapse.gd
allow: docs/codex/tasks/ISSUE-2532-zero-size-effect.md
allow: docs/codex/reports/2026-12-20_ISSUE-2532-zero-size-effect.md
```
