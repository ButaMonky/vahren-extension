# #1482 段階① 原作の能力の名前を受け付ける

仕様 [BATTLE-VT-COMBAT.md](../tasks/BATTLE-VT-COMBAT.md) §1・§2・§6。計算と C++ は変えていない。

## したこと
- 共通の部品 `scripts/unit_stats.gd` で名前をそろえる：attack→atk、defense→def、数の move→移動の速さ（今の speed）。新しい名前を優先。文字の move は今どおり動き方。
- 新しい欄（mp・magic・magdef・dext・hprec・mprec・brave・consti・summon_max・custom）を捨てずに残す（計算はまだ使わない）。
- 新方式（作品の `rules.combat` が `"vt"`、または戦闘の stage・rules に `combat`）では speed を移動に使わず、`action_speed` に移しておく（段階②で使う）。移動は move、無ければ 1.0。
- 入口：data_loader（units_for／書かれたままを返す raw_units_for）、battle_sim の setup、strategy/core の setup_data、growth（growth・growth_pct・growth_max・troop_ranks）、scenario_equipment、scenario_authoring の範囲チェック、strategy_battle（新方式なら stage に combat を渡す）、unit_roster_editor（表示はそろえた値、書き戻しは作者が書いた名前へ）。
- 作者の辞書は書き換えず複製を作る。直す所が無い兵種は同じ辞書を返すので、今の作品は変わらない。作品の保存は書かれた形のまま（新しい欄も残る）。

## 試験（Linux・Godot 4.7.2 ヘッドレス）
| 試験 | 成功 | 失敗 |
|---|---:|---:|
| check_vt_stat_names（追加） | 37 | 0 |
| check_strategy ほか関係する既存17本 | 全件 | 0 |
| 画面の試験6本 | 5本 全件 | 1本で1件 |

check_strategy の出力は作業前と処理時間以外同じ（照合値不変）。editor_map_test_battle_roster の1件「ギミックの帯にも編成を開く入口がある」は変更前の HEAD でも失敗する。

## 残り
- 古い名前の作品を新しい名前で保存し直すこと（§8）は、保存形式が変わるので見送り。
- C++ の欄と計算は段階②。値の範囲チェックと編集欄は段階⑤。
