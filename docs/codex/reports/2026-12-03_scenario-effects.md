# 作品専用の状態効果と兵種の耐性

## まとめ

戦略地図の「効果を作る…」で作品専用の状態を作り、技の「命中で付く状態」で選べる。兵種を複製すると「状態への耐性」で分類ごとに強さを設定できる。通常戦闘とおまかせ戦闘が同じ効果の定義を受け取る。共通ライブラリの効果や地図ファイルは書き換えない。

## 動作の確認

1920×1080 の編集画面で「灰霧」を作り、範囲技へ割り当てた。二人の騎士のうち一人だけに灰霧への耐性 50% を付けた。外部の戦場を参照した作品を書き出してフォルダーごと移動し、元の戦場が見えない状態で開き直した。戦略の出撃から通常戦闘へ移ると、同じ攻撃が二人に当たり、灰霧による体力の減少は耐性なしの騎士が8、耐性50%の騎士が4だった。

![戦略地図の「効果を作る」で灰霧を設定](images/scenario-effects.png)

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 効果の制作・技と耐性・移動した作品から通常戦闘 | 31 | 0 |
| 作品ごとの効果の登録と戦闘 | 10 | 0 |
| 効果と技の参照、作品の検査 | 13 | 0 |
| 既存の命中状態（編集・戦闘） | 25 | 0 |
| 既存の兵種、共通の効果、作品検査、持ち運び | 113 | 0 |
| 既存の段差、効果、地形の効果、動き方 | 73 | 0 |

既存の回帰試験で使う照合値7本は `cb28a9fe94cc8b20`、`cff916ab0a8e1e91`、`dcedb91280542acf`、`13ab8986ad71cb77`、`82ce807572a4cf71`、`e98d8714e5bed192`、`e451754a4e21329a` と一致。旧定義の互換修正後は、関連する7本の試験をもう一度実行した。

## 決めたこと

- 新しい効果は仮の持続時間を3秒とした。命中時に新しく選ぶには正の持続時間が必要。使われている効果の持続時間を0にする操作や削除では、参照している技の名前を表示する。すでに保存された毒・冷えの旧設定は読み込める。
- 耐性は0%で通常、50%で効果が半分、100%で無効。負の値は弱点になる。武器の直接ダメージと効果の時間はこの欄の対象外。編集画面の入力範囲は −100〜100%。以前の範囲外の値はその欄を編集するまで保持する。
- この作業では作品専用の効果を技から参照させた。世界ごとに持ち運べる地形定義や装備との接続は残っている。

作業元は `94529c9`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-scenario-effects-dec03`。

## 範囲検査

```text
OK  docs/codex/reports/2026-12-03_scenario-effects.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/scenario-effects.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/data_loader.gd（許可：prototypes/09_strategy/scripts/data_loader.gd）
OK  prototypes/09_strategy/scripts/editor/panel_effects.gd（許可：prototypes/09_strategy/scripts/editor/panel_effects.gd）
OK  prototypes/09_strategy/scripts/effect_data.gd（許可：prototypes/09_strategy/scripts/effect_data.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_authoring.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_authoring.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_effect_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_effect_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_battle.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_battle.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd（許可：prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd）
OK  prototypes/09_strategy/tests/check_scenario_effect_binding.gd（許可：prototypes/09_strategy/tests/check_scenario_effect_binding.gd）
OK  prototypes/09_strategy/tests/check_scenario_effect_defs.gd（許可：prototypes/09_strategy/tests/check_scenario_effect_defs.gd）
OK  prototypes/09_strategy/tests/editor_scenario_effects.gd（許可：prototypes/09_strategy/tests/editor_scenario_effects.gd）
結果：OK 18 件、NG 0 件
```
