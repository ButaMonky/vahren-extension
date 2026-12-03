# 作品の兵種と配属

## 1. まとめ

戦略地図の「兵種と配属…」から、作品独自の兵種を作り、人材の隊長・配下や召喚技に使える。作品を書き出すと兵種が使う動きと画像も同梱される。移動先の新しいアプリデータの保存先で作品を開き、進行をセーブして読み直した後、通常戦闘で配下の体力・攻撃・動きが反映されることを確認した。

| 確認項目 | 結果 |
| --- | --- |
| 兵種の制作 | 内蔵兵種を複製して名前・能力・移動・攻撃の種類・動きのファイルを編集できる |
| 配属と参照 | 隊長と配下を個別に設定できる。配属や召喚に使っている兵種は削除できない |
| 保存と検査 | 作品単位で定義を保存する。内蔵IDとの重複、無効な能力や参照を検査する |
| 通常戦闘とおまかせ戦闘 | 出撃データから同じ兵種一覧を使う。既存の戦略照合値が一致した |
| 持ち運び | 元の素材を移動して読めなくし、別のプロジェクト場所・アプリデータの保存先から確認した |

## 2. 変更したファイル

- `unit_roster_editor.gd`、`strategy_map_editor.gd` に兵種・配属の画面と召喚の選択肢を追加した。
- `scenario_authoring.gd`、`scenario_assets.gd` で兵種の保存・検査・素材の同梱を扱う。
- `data_loader.gd` の `units_for(scenario_or_stage)` で内蔵と作品の兵種を読み、`strategy_data.gd` と `strategy_battle.gd` から使う。
- `check_unit_roster_editor.gd` と `check_portable_scenario.gd` で画面操作と持ち運びを確かめる。

## 3. 確認

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 兵種の制作と配属（1920×1080 ウィンドウ） | 18 | 0 | |
| 作品を書き出す側と別の場所で開く側 | 9 + 18 | 0 | |
| 召喚の制作と試戦 | 19 | 0 | |
| 既存の戦略 | 合格 | 0 | `dcedb91280542acf` |
| 制作から戦闘・章分岐までの既存試験 | 19 | 0 | |

## 4. 画面で確かめる手順

1. 「戦略地図を作る」で作品を開き、「兵種と配属…」を押す。
2. 兵種を選び「複製して作る」で体力や動きを変える。人材の「隊長の兵種」または「配下の兵種」に登録する。
3. 保存して開き直すか「作品を書き出す…」から移して試遊し、人材を出撃させる。

## 5. 決めたことと残り

- 初期の兵種は内蔵の定義から複製する形にした。新しい絵は動きのファイルで指定できる。チップを直接取り込む画面は今後の範囲。
- 今回の持ち運び試験は同じPCで別のプロジェクト場所・アプリデータの保存先を使い、受け取った側で進行を保存して通常戦闘の開始まで確かめた。
- 作業元は `prototypes-02-09` の `93bd7fe`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-authoring-roundtrip-dec03`。

## 6. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_scenario-troop-roster.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/data_loader.gd（許可：prototypes/09_strategy/scripts/data_loader.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_assets.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_assets.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_authoring.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_authoring.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_battle.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_battle.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_data.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_data.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd（許可：prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd）
OK  prototypes/09_strategy/tests/check_portable_scenario.gd（許可：prototypes/09_strategy/tests/check_portable_scenario.gd）
OK  prototypes/09_strategy/tests/check_unit_roster_editor.gd（許可：prototypes/09_strategy/tests/check_unit_roster_editor.gd）
結果：OK 10 件、NG 0 件
```
