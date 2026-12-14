# #2092 MP を得る技（技の mp が負）と、上限を超えて貯まる MP

## 原因
原作の技の mp は使うときに引く量で、負なら MP が増える（MP −= mp）。増えた MP は最大で止めない。Ex は負を 0（消費なし）として捨てていたので、MP を貯めてから大技を撃つ兵種が、大技を永遠に撃てず、貯める技だけを繰り返していた。

## したこと
- `native/godot/battle_native_types.cpp`：skill_mp の負を残す。
- `native/core/battle_core.h`：`vt_mp_enough` は負の mp を常に使える（沈黙なら使えない）。`vt_spend_mp` は負なら MP を足し、最大で止めない。`vt_mp_add_capped`（最大まで足すが、もう超えている MP は減らさない）を足した。
- 回復の弾の attr mp（battle_classic.cpp）・魔吸（battle_damage.cpp の2か所）は `vt_mp_add_capped` を使う。
- `scripts/unit_stats.gd`：skill_mp の負を 0 にしない。
- 試験 `tests/check_vt_mp.gd`：今までの「mp -1 は消費 0」を「-1 はそのまま渡る（使うと 1 増える）」に改めた（原作どおり）。負の mp の試験を足した。

## 確かめたこと
- CI が組み直した DLL で、check_vt_mp ほかを回す（PR に書く）。照合値は変わらない見込み（試験用のデータは負の mp を使わない）。
- DLL は CI（Native build、run 49306608383）が組み直した物を入れた。この PC には godot-cpp が無く、手元で組み立てられないため。
- その DLL で check_vt_mp 28 件・check_classic_status 25 件・check_issue_1894 24 件・check_issue_2037 7 件 通過。check_determinism の照合値は変わらない（cb28a9fe94cc8b20）。CI の Golden checks（linux・windows）と Windows の DLL の試しも通過。
