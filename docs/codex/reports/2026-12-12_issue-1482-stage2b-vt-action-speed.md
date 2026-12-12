# #1482 段階②b 行動の速さと歩く速さ

仕様 [BATTLE-VT-COMBAT.md](../tasks/BATTLE-VT-COMBAT.md) §2・§3.3（段階②b の決めは §2 に追記）。作品の `rules.combat` が `"vt"` のときだけ。旧方式の計算・乱数の回数・途中保存・照合値は不変。

## したこと
- C++ のユニットに行動のゲージ2本。毎刻み `speed × (100 ÷ tick_rate) ÷ 効果の cooldown_mul` を足す（境目で頭打ち）。ゲージ1が `rules.vt.action_border`（既定4000）で「行動の回」：今の狙い直しの代わりに狙いを決め直し、`−400〜0` の自前乱数へ戻す。
- 技（攻撃・回復・補助・連射・指定技）はゲージ2が境目以上で使え、使うと0へ（連射は撃ち始めと撃ち終わり）。新方式では技の cooldown を使わない。
- 移動の命令（ORDER_MOVE）で歩いている間は技を始めず、敵へ寄りもしない（指定技は除く）。
- 歩く速さ：段階①で move が C++ の速さに写っていることを確認。新方式では `rules.vt.move_scale`（既定1）を掛けるだけ。speed は入らない。
- speed を書かない兵種は今の cooldown 秒と同じ間隔になる値（境目 ÷ (cooldown × 100)）。
- 途中保存：新方式の戦闘だけ版30でゲージを書く。旧方式の戦闘は今の版・中身のまま（試験で段階②a の .so と md5 一致）。
- GDScript：`unit_stats.gd` の `vt_native` が `action_speed` を渡す。C++ に `get_vt_gauges()`（試験・表示用）。
- 既存の試験2本の作り（目的は不変）：check_vt_damage の新方式の兵に speed 100・move を付けた（作品の speed が行動の速さになったため）。check_vt_stat_names の「speed が移動の速さにならない」は、敵から離れる移動の命令で歩いた位置で比べるようにした（狙いを決める間が変わったため）。

## ビルド
- Linux：`GODOT_CPP=/tmp/gcpp scons platform=linux target=template_release` → `scons: done building targets.`（3,017,568 バイト）
- Windows：同じに `platform=windows use_mingw=yes` → `scons: done building targets.`（2,557,952 バイト、依存は KERNEL32・msvcrt）。Windows 実機では未実行。

## 試験（Linux・Godot 4.7.2 ヘッドレス）
| 試験 | 結果 |
|---|---|
| check_vt_action_speed（追加） | 成功22・失敗0 |
| check_vt_damage | 成功41・失敗0 |
| check_vt_stat_names | 成功37・失敗0 |
| 戦闘の関係する試験101本（check_strategy を含む） | 99本成功。失敗2本は基準（段階②a の .so）でも同じ：check_ground_skill 5件、check_battle_timeout は読み込みの誤り（別の関数が無い） |
| 照合値 | 101本の出力を基準と比べ、違いは保存先の名前・実時間で揺れる刻み数・新方式の値だけ |
| C++ core_tests 5本 | 5本成功 |

## 残り
- 行動の速さの成長（growth の speed）を戦闘へ渡す。補助の技の `first_delay` は新方式では効かない。
- 先制の近接技・潰走・逃げ判断（解析の確認後）、自然回復は段階③。
- 原作の move からマス/秒への換算（move_scale）は移植の作業で決める。
