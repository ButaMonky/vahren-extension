# #2108 新方式の回復：負の hprec・mprec を原作どおり効かせる

## したこと
- `scripts/unit_stats.gd`・`native/godot/battle_native_types.cpp`：hprec・mprec の負を 0 にしない（数でなければ 0、±1e9 で止める）。
- `native/core/battle_damage.cpp` の `vt_regen`：負の hprec は毒でも行動の回ごとに体力を減らし、0 以下で倒す。負の mprec は魔力を 0 まで減らす（原作 0x57DF90）。
- Windows の DLL は CI（native-bin）で作ったもの。

## 確かめたこと
- CI の DLL で check_vt_mp 31 件（負の回復の試験を足した）・check_vt_status 44 件・check_classic_status 25 件・check_issue_1894_classic_status・check_issue_2037_stat_bonus 7 件 通過。
- check_determinism の照合値は cb28a9fe94cc8b20 のまま。
