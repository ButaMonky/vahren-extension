# #1482 段階③ 魔力と回復

仕様 [BATTLE-VT-COMBAT.md](../tasks/BATTLE-VT-COMBAT.md) §3.2・§4（段階③の決めは §4 に追記）。作品の `rules.combat` が `"vt"` のときだけ。旧方式の計算・乱数の回数・途中保存・照合値は不変。

## したこと
- C++ のユニットに今の魔力 `vt_mp`。最大は型の `mp`（兵種の mp）。戦闘開始時・召喚時は最大、変身の後は今の魔力のまま次の姿の最大で頭打ち。
- 技の消費 `skill_mp`：足りなければ技を始めず、ゲージ2も使わず境目で待つ（攻撃・回復・補助・連射・指定技）。技を始めたときに減らし、連射は撃ち始めの1回だけ。0 以下（原作の -1 を含む）は消費なし。
- 自然回復：「行動の回」（段階②b のゲージ1）ごとに hp += hprec、mp += mprec（最大まで）。倒れた兵・建物は除く。乱数は引かない。毒・沈黙で止める判定の入口（`vt_regen_hp_blocked`・`vt_regen_mp_blocked`、今は常に偽）だけ用意（状態異常は段階④）。
- 途中保存：新方式の戦闘は版31で魔力も書く（版30を読むと型の最大で埋める）。旧方式の戦闘は今の版・中身のまま（試験で段階②b の .so と md5 一致）。
- GDScript：`unit_stats.gd` の `vt_native` が `mp`・`hprec`・`mprec`・`skill_mp` を渡す。技の `mp` は `with_skill_damage` で型の `skill_mp` に写す（兵種の `mp` は最大なので名前を分けた）。兵種に `skill_mp` を直接書くと普段の攻撃の消費になる。C++ に `get_vt_mp()`（試験・表示用、[今の魔力, 最大] の並び）。
- 既存の試験1本の作り（目的は不変）：check_vt_action_speed の「途中保存の版 30」を「版 30 以上」にした（段階③で版31になったため）。

## ビルド
- Linux：`GODOT_CPP=/tmp/gcpp scons platform=linux target=template_release` → `scons: done building targets.`（3,021,664 バイト）
- Windows：同じに `platform=windows use_mingw=yes` → `scons: done building targets.`（2,560,512 バイト、依存は KERNEL32・msvcrt）。Windows 実機では未実行。
- 道具：g++ 13.3.0、MinGW-w64 g++ 13-posix、godot-cpp 27d9dd2。

## 試験（Linux・Godot 4.7.2 ヘッドレス）
| 試験 | 結果 |
|---|---|
| check_vt_mp（追加） | 成功25・失敗0 |
| check_vt_action_speed | 成功22・失敗0 |
| check_vt_damage | 成功41・失敗0 |
| check_vt_stat_names | 成功37・失敗0 |
| 戦闘の関係する試験101本（check_strategy・check_vt_mp を含む） | 99本成功。失敗2本は基準（段階②b の .so）でも同じ：check_ground_skill 5件、check_battle_timeout は読み込みの誤り（別の関数が無い） |
| 照合値 | 101本の出力を基準と比べ、違いは保存先の名前・実時間・実時間で揺れる刻み数や会話の番号・辞書の並び・新方式の値だけ（揺れる2本は同じ .so で回し直して揺れを確認） |
| C++ core_tests 5本 | 5本成功 |

check_vt_mp の旧方式の固定値（段階②b の .so で取った値、今回も同じ）：
- fight：`tick=150 winner=-1 hash=e867828f6d587cda`、途中保存 版1 md5 `35344351d6cbe2c8fbf073c333dad68c`
- heal：`tick=150 winner=-1 hash=b86e1e0ac1b40e4d`、途中保存 版1 md5 `acbc3fcd08e9106edaf95713a8654e4e`

## 残り
- 戦闘画面の魔力の表示（今回は作らない。`get_vt_mp()` で読める）。
- 成長の mp・hprec・mprec を戦闘へ渡す。
- 毒・沈黙で自然回復を止める中身、魔吸（段階④）。
- 倒れた本人の指定技（update_defeated_skill）はゲージと同じく魔力も見ない（始めたときの消費は引く、0 で止まる）。
- 版30の途中保存を読んだときの魔力の埋め方は試験していない（版30は段階②b の手元の枝だけで、配られていない）。
