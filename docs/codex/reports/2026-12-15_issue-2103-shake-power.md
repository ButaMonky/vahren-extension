# #2103 原作式の技の画面の揺れの強さを変えられるようにする

## したこと
- `scripts/classic_shot_looks.gd`：部品の shake_power（幅、既定 2・上限 64）を style に入れる。`Shake` に power を持たせ、揺れている間は強いほうを使う。`offset(scale)` で全体の倍率を掛ける。configure で classic_shake_scale を読む（0〜8、読めない値は 1）。
- `scripts/battle_view.gd`：弾が出たとき部品の幅で揺れを始め、全体の倍率を掛けて動かす。
- `scripts/battle_sim.gd`：舞台の classic_shake_scale を決まりより先に使う。
- `scripts/classic_skill.gd`：欄の一覧に shake_power（Ex の欄）。
- `data/rules.json`：classic_shake_scale = 1.0。

## 確かめたこと
- check_classic_shot_looks 59 件・editor_classic_shot_looks 15 件・check_classic_skill 172 件 通過。見た目だけなので照合値は変わらない。
