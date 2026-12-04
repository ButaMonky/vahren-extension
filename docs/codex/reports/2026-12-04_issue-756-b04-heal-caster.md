# #756 B04 の回復下見で術者を含む4枠を確認

味方1、味方2、敵、術者の体力を、回復前の `[40, 100, 40, 100]` と回復後の `[58, 100, 40, 100]` で照合する。傷ついた味方1が18回復し、味方2、敵、術者の体力が変わらないことを確認する。更新箇所は `check_b04_skill_sample.gd` の期待値。

## 確認結果

Windows の Godot 4.7.2 を画面なしで実行した。修正前の B04 は成功25・失敗1で、回復の下見だけが失敗した。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| B04 の稽古作品 | 26 | 0 |
| 味方回復 | 11 | 0 |
| 回復の制作 | 25 | 0 |
| 命中時の指定解除 | 32 | 0 |

## 変更範囲

作業の起点は `da31746`、作業場所は `%LOCALAPPDATA%/Temp/vahren-b04-756-worktree`。Issue #756 の許可範囲を一時仕様書に記載し、`check_scope.py` で確認した。

```text
OK  docs/codex/reports/2026-12-04_issue-756-b04-heal-caster.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/check_b04_skill_sample.gd（許可：prototypes/09_strategy/tests/check_b04_skill_sample.gd）
結果：OK 2 件、NG 0 件
```
