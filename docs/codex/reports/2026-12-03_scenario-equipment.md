# 人材ごとの初期装備を作る

## まとめ

戦略地図の「装備…」で作品専用の装備を作り、人材ごとに武器・防具・装飾品を各1つ割り当てられる。同じ兵種の別の隊長と配下は元の能力で戦う。装備は作品の保存・持ち運び・プレイセーブに含まれる。「作品の検査」から、無効な指定を外す画面を開ける。

![見張りの長弓と上着を隊長の初期装備に指定した画面](images/scenario-equipment.png)

### 戦闘で確かめたこと

- 体力補正が +25 と +7 の装備を付け、通常戦闘でその弓兵だけが体力72（元は40）で出撃した。
- 弓に通常攻撃の射程 +4 マスを設定し、元の射程より離れた相手への命中を確認した。
- 同じやけどを受けると、火耐性40%の装備をした隊長は最初に2.4、装備なしでは4のダメージを受けた。

### 決めたこと

装備の種類は作成時に固定した。能力と耐性は複数の装備の補正を足した後で、その能力の範囲に収める。装備の射程は通常攻撃に使い、専用技は技の編集画面で決めた射程で発動する。戦場での入手・着脱の操作は今後の作業。

## 試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 1920×1080の装備制作・保存・移動・検査・通常戦闘 | 24 | 0 |
| 装備の合算、壊れた設定の扱い、兵種の保持 | 32 | 0 |
| 作品の検査、兵種と配属、状態効果、持ち運び | 106 | 0 |

既存の照合値7本は `cb28a9fe94cc8b20`、`cff916ab0a8e1e91`、`dcedb91280542acf`、`13ab8986ad71cb77`、`82ce807572a4cf71`、`e98d8714e5bed192`、`e451754a4e21329a` と一致した。

画面試験はファイル選択の合図を直接送っていた。検査結果から装備画面を開く前に、ファイル選択の窓が閉じるまで1フレーム待つよう試験を改めた。該当試験を再実行し、エラーが消えたことを確認した。

作業元は `ca8e66c`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-scenario-equipment-dec03`。

## 範囲検査

```text
OK  docs/codex/reports/2026-12-03_reference-capability-inventory.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/2026-12-03_scenario-equipment.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/scenario-equipment.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/strategy/core.gd（許可：prototypes/09_strategy/scripts/strategy/core.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_authoring.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_authoring.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_equipment.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_equipment.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_equipment_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_equipment_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_battle.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_battle.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd）
OK  prototypes/09_strategy/tests/check_scenario_equipment_model.gd（許可：prototypes/09_strategy/tests/check_scenario_equipment_model.gd）
OK  prototypes/09_strategy/tests/editor_scenario_equipment.gd（許可：prototypes/09_strategy/tests/editor_scenario_equipment.gd）
結果：OK 14 件、NG 0 件
```
