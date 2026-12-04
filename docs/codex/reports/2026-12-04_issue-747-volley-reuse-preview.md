# #747・#648 連射の硬直終了と最短再使用を別々に下見

技を作る画面で連射を有効にすると、下見の帯に硬直終了と最短再使用が出る。硬直が先に終わり攻撃間隔が残っているあいだは「再使用待ち」と表示する。最短再使用の印を押すとその時刻へ移る。対象が射程内にいて発動条件が成立した場合、次の溜めを最も早く始められる刻みを示す。

「攻撃間隔」は選んだ人材の兵種と装備を反映した秒数から始める。入力を変えると下見だけを試し直せる。戦闘中の状態効果で変わった攻撃間隔は入力で試す。人材を選び直すと、その人材の装備込みの値へ戻る。

![硬直は終わり、再使用の時刻を待っている連射](images/volley-reuse-timing.png)

| 条件 | 最終発射または中断 | 硬直終了 | 最短再使用 |
|---|---:|---:|---:|
| 4発、攻撃間隔0.5秒、硬直0.4秒 | 33 | 45 | 49 |
| 4発、攻撃間隔0.25秒、硬直0.6秒 | 33 | 51 | 51 |
| 3発設定、2発目で中断、攻撃間隔0.5秒、硬直0.5秒 | 18 | 33 | 34 |

通常戦闘の2例と下見を照合した。実戦の攻撃間隔は単精度で毎刻み残り時間を減らすため、30刻み/秒で0.5秒の指定は実際に16刻みかかる。中断の例では残弾を取り消す刻みから両方を数える。下見は次の発動や第二波の軌道を描かず、最短時刻までを確認する。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 連射の制作・保存・通常戦闘、Windows Radeon OpenGL 1920×1080 | 37 | 0 |
| 実戦の連射・中断・再使用 | 18 | 0 |

戦闘計算、地図の読み書き、保存形式に差分はない。対象が射程外へ出た後の追尾弾や連鎖弾の軌道確認は #648 に残る。

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-747-volley-reuse-preview.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/volley-reuse-timing.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_projectile_volley.gd（許可：prototypes/09_strategy/tests/check_projectile_volley.gd）
OK  prototypes/09_strategy/tests/editor_projectile_volley.gd（許可：prototypes/09_strategy/tests/editor_projectile_volley.gd）
結果：OK 5 件、NG 0 件
```
