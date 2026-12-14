# #2101 原作式の技：pair_next・just_next を最初の部品と一緒に出す

## したこと
- `native/core/classic_core.cpp` の `ClassicRunner::cast`：最初の部品が出たら、その部品の pair_next・just_next を同じ所・同じ目標・同じ発動の組で出す。Lua から部品を直接出す `cast_part` には足さない。
- `spawn_part`：rush の i 発目の弾は next_order の順番を i から始める（1発目は一覧の1つ目、2発目は2つ目）。
- Windows の DLL は CI（native-bin）で作ったものを入れた。

## 確かめたこと
- CI の DLL で check_classic_pair_next 5 件・check_classic_afterdeath 11 件・check_classic_summon 15 件・check_issue_2051_joint_skill 6 件 通過。
- check_determinism の照合値は cb28a9fe94cc8b20 のまま。
- 作者の PC の原作の作品で、鞭の技の絵（伸びる部品と縮む部品）が順に出るようになったことを確かめた。
