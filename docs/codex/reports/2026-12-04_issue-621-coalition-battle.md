# #621　両軍240部隊・召喚の計算を測る

自作の平地に隊長1人と兵7人で1部隊を作り、片側120部隊・960体、両側240部隊・1,920体を既存の戦闘計算で配置した。配置区域を指定し、各部隊の座標は通常戦闘と同じ `Deploy.place_stage` に任せた。召喚ありの回は両陣営で1人ずつを術者にし、1回2体・術者ごとの生存上限2体、射程20マス、溜め0.2秒の通常の召喚技を持たせた。

## 条件と結果

Windows、AMD Ryzen 7 7735HS、Godot 4.7.2、同梱の戦闘DLL。128×108マスの平地、攻守各50×100マスの配置区域、オブジェクトと演出なし、種621。両陣営のAIを有効にし、召喚なしの回は開始時に青1部隊へ前進命令を送った。900刻み（30 Hzで30秒ぶん）を各3回計測した。時間は配列取得を含む `BattleSim.step()` の実時間。区間は各回の値の最小と最大。

| 条件 | 初期化 ms | 1刻みの中央値 ms | p95 ms | p99 ms | 1刻みの最大 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| 召喚なし | 199.27～264.70 | 0.55～0.80 | 0.92～1.80 | 7.88～13.29 | 11.05～20.76 |
| 両軍が召喚 | 227.87～331.13 | 0.55～0.73 | 0.99～1.75 | 8.12～14.02 | 10.54～20.33 |

各回で12件成功・0件失敗。両軍各120部隊の全員が所属を保って出現し、開始時の1,920体の座標に同値の組はなかった。青への前進命令が対象部隊に届き、両条件で戦闘不能が出た。召喚ありでは79刻み目に両軍の術者が各2体を別の部隊に加え、累計1,924体・242部隊になった。900刻み時点は両条件とも決着前で、生存数は召喚なしで青437・赤423、ありで青461・赤426だった。各回で3条件（人数、部隊数、初回召喚の刻み）を再現した。

同じWindowsで既存の `bench_sim.gd` は342体・30部隊、初期化50 ms、1刻み平均0.21 ms、p99 1.03 ms、最大1.63 ms。既存の `check_summon_wave.gd` は11件成功・0件失敗。`check_determinism.gd` の標準ケースは `tick=2942 winner=1 hash=cb28a9fe94cc8b20` で同じ種の2回が一致した。

## 製品の経路と今後の確認

- 戦略の現在の設定値はLv1の兵8人に隊長が加わる。レベルと技能で兵の上限が増える。今回の試験は作者が示した隊長込み8人で生成した。戦略出撃は同じ拠点から選んだ人材と相手拠点の守備人材を戦闘へ渡し、複数勢力からの戦略援軍や本隊23～30部隊の上限はこの経路に含まれていない。[`rules.json`](../../../prototypes/09_strategy/data/strategy/rules.json) [`core.gd`](../../../prototypes/09_strategy/scripts/strategy/core.gd)
- 地図エディターの試験戦闘は攻守各1部隊に両軍合計6部隊を追加でき、各部隊は兵99人まで設定できる。今回のデータは通常戦闘の部品へ直接渡した。[`data_loader.gd`](../../../prototypes/09_strategy/scripts/data_loader.gd)
- 通常技には1回12体・術者ごとの生存24体までの入力範囲がある。今回測ったのは両軍各2体の追加。多数の術者が同時に呼び続ける場合の負荷は残る。[`combat_skill.gd`](../../../prototypes/09_strategy/scripts/combat_skill.gd)
- 1920×1080でのユニット、技・粒子、カメラ移動の描画計測、戦略援軍の選定と帰還、決着と保存・再開はこの試験の外にある。陣営各120部隊の試験をこれらの経路に広げて確認する。#458と#521は512×512の地形描画とパンを計測した記録。 [#458](2026-12-04_issue-458-large-battle-render-target.md) [#521](2026-12-04_issue-521-large-battle-pan-performance.md)

## 再現

Godot 4.7.2で未インポートの作業コピーでは、先に通常の `--headless --path prototypes/09_strategy --import` を実行する。以下のコマンドはリポジトリのルートから実行する。

```powershell
godot --headless --path prototypes/09_strategy --script res://tests/bench_coalition_battle.gd
godot --headless --path prototypes/09_strategy --script res://tests/bench_sim.gd
godot --headless --path prototypes/09_strategy --script res://tests/check_summon_wave.gd
godot --headless --path prototypes/09_strategy --script res://tests/check_determinism.gd
```

起点 `e735ae72182501a63de441860f606be4cef896ec`。枝 `codex/large-coalition-battle-verification`。[#621の担当範囲](https://github.com/ButaMonky/vahren-extension/issues/621#issuecomment-7401659238)

```scope
allow: prototypes/09_strategy/tests/bench_coalition_battle.gd
allow: docs/codex/reports/2026-12-04_issue-621-coalition-battle.md
```
