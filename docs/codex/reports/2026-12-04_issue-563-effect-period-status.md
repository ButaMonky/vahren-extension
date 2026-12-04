# #563 周期Luaで条件付きの強化や弱化を付ける

## まとめ

「効果を作る」の周期Luaで、`apply_status("効果ID")` を使って、条件を満たした対象自身に続く時間のある状態を一つ付けられるようにした。回復かダメージを同じ周期に一つ指定できる。下見には体力の変化と、状態の表示名とIDを表示する。

~~~lua
if hp() < max_hp() / 2 then
    heal(3)
    apply_status("morale_surge")
end
~~~

この例では、攻撃の倍率や続く秒数を設定した「高揚」を `morale_surge` のIDで別に作る。体力が半分未満になると、今この効果を受けている対象が回復して強化される。

![1920×1080の周期Luaで体力の変化と高揚を確認](images/2026-12-04_effect-period-status.png)

## 戦闘と保存

- 状態の要求は効果を走査している間に順番どおり覚え、ネイティブの刻みが終わってから適用する。その刻みに倒れた対象は除く。能力補正の計算は次の刻みから新しい状態を使う。
- 状態の重なり、期限、耐性は通常の計算を使う。実戦の確認では攻撃のダメージが10から20に変わり、耐性50%の相手では15になった。指定の期限を過ぎると10に戻った。
- 未定義のID、時間0の状態、途中にヌルを含むID、状態や体力の二重指定、実行時の異常があった回は、体力と状態の変更を両方取り消す。こうした試験で出る警告は確認用。
- 要求を戦闘の刻みの終わりに適用し、通常の状態一覧に入れる。保存の形式、C++、地図の読み書きの変更はない。
- Luaから攻撃の倍率などの数値を直接変更する機能は今回の範囲外。条件に合うときに、作者が定義しておいた状態を選んで適用する。

## 確かめたこと

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 条件付き状態（Windows 1920×1080、ボタンを座標で操作、最終版） | 24 | 0 |
| 条件付き状態（画面なし、最終版） | 22 | 0 |
| 従来の周期Lua（最終版） | 18 | 0 |
| 戦闘の効果（照合値 `82ce807572a4cf71`） | 22 | 0 |
| 戦闘の途中保存 | 26 | 0 |
| 地形の効果Lua | 16 | 0 |
| 技の命中Lua拡張 | 24 | 0 |

幅1920、高さ1080の画面で「試す」をクリックして、ダメージと高揚の表示を確認した。存在しないIDのときの表示も調べ、保存するとLua本文が一致した。実戦の確認では、条件が偽の周期、耐性、重なりの上限、死亡、期限切れ、回復と状態の同時適用、周期の直後からの途中保存、異常時の取り消しを確かめた。実装前の専用試験は成功9、失敗10で、`apply_status` が存在せず強化されないことを確認した。

## 手で確かめる

1. 「効果を作る」で攻撃の倍率と続く秒数を持つ「高揚」を作る。
2. 別の周期効果に例のLuaを書き、効果IDを作った状態のIDに置き換える。
3. 「試す」で体力を最大の半分未満にして、回復と高揚の名前・IDを確認する。
4. この周期効果のある地形で戦い、条件を満たした対象に状態が付くことを確かめる。

開始 `a125d79ced4b7123440966180e44d68b9c893f0e`、作業ブランチ `codex/effect-period-lua-status`。Godot 4.7.2 Windows。


## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-563-effect-period-status.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_effect-period-status.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/effect_period_lua.gd（許可：prototypes/09_strategy/scripts/effect_period_lua.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_effect_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_effect_editor.gd）
OK  prototypes/09_strategy/tests/check_effect_period_lua_status.gd（許可：prototypes/09_strategy/tests/check_effect_period_lua_status.gd）
結果：OK 6 件、NG 0 件
~~~
