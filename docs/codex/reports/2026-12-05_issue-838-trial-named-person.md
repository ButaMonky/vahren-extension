# 作業報告：試験戦闘に作品の隊長を出す

## 1. まとめ

地図の「試験戦闘の編成…」で作品のJSONを選び、隊長欄を「兵種」「人材」で切り替えられるようにした。人材候補は今回選んだ作品だけ。名前・レベル・兵種のチップを見せ、作品で指定した兵と人数を初期入力する。通常戦闘と同じ処理で隊長の動き・技・装備を渡す。

「鈴の渡し場・技の稽古」のスズを選び、戦闘で技「水の印」が敵に命中して作品独自の鈍足が付くことと、命中の記録に「スズ」が出ることを確認した。

- Issue #838、起点 `13e6990619e8f98be2f76897022f2e21302ea332`、作業枝 `codex/838-test-battle-person`。
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`。
- 作品の指定は編成の窓を開いている間だけ。別の作品を選ぶと人材候補と選択を入れ替える。作品と人材の指定を地図や前回の編成に保存しない。表示するレベルは作品の設定値で、通常戦闘との挙動をそろえるため、試験戦闘用の能力補正は加えていない。

![1920×1080で、作品の人材「スズ」と兵種の「歩兵」を編成画面に表示](images/2026-12-05_issue-838-trial-named-person.png)

## 2. 確認

| 確認 | 成功 | 失敗 |
|---|---:|---:|
| 試験戦闘の人材選択、作品切り替え、一時データ（ヘッドレスおよび1920×1080） | 13 | 0 |
| 上の試験が起動した別プロセスの通常戦闘（配置、技の実命中、効果、人材名） | 7 | 0 |
| 既存の試験戦闘編成 | 30 | 0 |
| 既存の追加部隊 | 12 | 0 |
| 既存の技の試験（通常戦闘） | 26 | 0 |

戦略の照合値 `dcedb91280542acf` 一致。C++ と `battle_map.gd` は変更していないため、全試験と照合値7本の一括は実施していない。

## 3. 範囲検査

```text
OK  docs/codex/reports/2026-12-05_issue-838-trial-named-person.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-05_issue-838-trial-named-person.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/battle_hit_log.gd（許可：prototypes/09_strategy/scripts/battle_hit_log.gd）
OK  prototypes/09_strategy/scripts/data_loader.gd（許可：prototypes/09_strategy/scripts/data_loader.gd）
OK  prototypes/09_strategy/scripts/editor/editor_main.gd（許可：prototypes/09_strategy/scripts/editor/editor_main.gd）
OK  prototypes/09_strategy/scripts/editor/test_battle_setup.gd（許可：prototypes/09_strategy/scripts/editor/test_battle_setup.gd）
OK  prototypes/09_strategy/scripts/strategy/squad_authoring.gd（許可：prototypes/09_strategy/scripts/strategy/squad_authoring.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_battle.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_battle.gd）
OK  prototypes/09_strategy/tests/editor_trial_named_person.gd（許可：prototypes/09_strategy/tests/editor_trial_named_person.gd）
結果：OK 9 件、NG 0 件
```
