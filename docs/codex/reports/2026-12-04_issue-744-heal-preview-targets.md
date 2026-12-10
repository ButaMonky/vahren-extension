# #744・#648 回復の対象を術者と複数の味方から下見

回復技の「下見の体力・距離」を開くと、術者、味方2人、敵1人の現在体力・最大体力・体の縁の間隔を試せる。術者本人の間隔は0。1回の回復について、失った体力、体の縁同士の近さ、下見の番号順で対象を決める。番号順は術者、味方1、味方2。敵、倒れた味方、無傷の味方、射程外の味方は除外する。

選んだ候補1人に発動条件Luaを適用する。条件が偽ならその刻みは保留し、次点は回復しない。条件に渡す戦闘の刻みも下見で設定できる。入力した体力、距離、刻みは画面の下見のみに使う。

![術者の体力が30で12.75回復する下見](images/heal-preview-self.png)

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 回復の制作・Windows Radeon OpenGL 1920×1080 | 26 | 0 |
| 発動条件Lua・通常戦闘 | 22 | 0 |
| 味方回復・自己回復 | 11 | 0 |
| 発動条件Luaの制作画面 | 11 | 0 |

2人の味方の体力を175と225、最大体力を250にそろえ、回復量25で比較した。43刻み目はLuaで第一候補への回復を保留し、次点の体力225は維持した。44刻み目は第一候補だけを体力200へ回復した。制作画面と実戦で一致した。

戦闘の処理や地図の読み書きに差分はない。この下見は1回の発動を扱う。再使用までの時間と、対象が変わった後の弾道は #648 の残り。

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-744-heal-preview-targets.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/heal-preview-self.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_heal_skill_editor.gd（許可：prototypes/09_strategy/tests/check_heal_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_skill_cast_lua.gd（許可：prototypes/09_strategy/tests/check_skill_cast_lua.gd）
結果：OK 5 件、NG 0 件
```
