# #1980 原作式の技：gun_delay の名前の種類の上限を 4096 に

## したこと
- gun_delay の名前（技の系統）の番号の上限を 256 から 4096 にした（C++ の `CLASSIC_GUN_KEYS`、battle_sim.gd の `GUN_KEYS`）。
- 撃ち手ごとの残りの回数（`classic_gun_wait`）は、使った番号までの長さの配列のまま。途中保存の形は変わらない。

## 確かめたこと
- check_classic_gun_delay（成功 14。番号 300・4095 を登録でき、4096 は登録できない）
- check_checkpoint_objects、check_determinism（cb28a9fe94cc8b20）、check_classic_skill（成功 164）
