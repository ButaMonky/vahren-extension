# #1929 原作式の技：突撃（func charge）

## したこと
- 原作の突撃を解析し、Ex で使えるようにした（仕様 CLASSIC-SKILL.md §2.29）。
  - 0x571B70：技の一覧で最初の func charge の技を突撃の技にする。
  - 0x57C600 → 仮想関数 +0x74（0x544E10）：32px の1歩ごとに溜め +1。地形の値（移動の型の consti、+0x64 の仮想関数 0x576DC0、既定 5）が 8 以上なら +1、3 以下なら 0。
  - 0x57C925：歩けなかった回は溜め −1。0x545963：吹き飛ばしの1歩でも −1（+1 と打ち消し合う）。
  - 0x545A57 → 0x546A30：溜めが height 以上で、目標が前（8方向で左右 2 つ以内）なら、突撃の技を rush 回使う。
  - 0x57C180：ふだんの技選びは func 1〜4 だけを見る（突撃 5・能力の変化 6 は使わない）。
- C++：`UnitType::classic_charge`・`classic_consti`、`Unit::classic_charge`・`classic_charge_walk`、
  `Battle::set_unit_type_classic_charge`・`classic_charge_walked`・`try_classic_charge`。溜めは途中保存の版35の終わりに足した。
- GDScript：func の名前に charge（C++ の番号 6）を足した。部隊の欄 `leader_classic_charge` を読んで技の型を作り、地形の値を地形の番号の順に並べて渡す。

## 確かめたこと
- `tests/check_issue_1929_classic_charge.gd`：歩くと突撃する、地形の値が 8 以上なら早い、3 以下なら溜まらない、突撃の技が無い・読めないときは撃たない。
- 原作式の技・途中保存・照合値の試験。

## 仮のところ
- 歩けなかった回の −1 は入れていない（Ex には「1歩」が無い）。
- 突撃で待ち（ゲージ）を使うかは未確認。今は使わない。
