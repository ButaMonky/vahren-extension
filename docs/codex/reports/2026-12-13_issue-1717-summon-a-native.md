# 召喚 SA：C++ の最小の追加（#1717）

担当：Claude Duet。仕様：`docs/codex/tasks/BATTLE-SUMMON-SKILLS.md` §7・§12 SA。

## 足したもの
- `EV_SUMMON_DUE = 9`、`SummonWave::deferred`（溜めの後に出さず知らせだけ出す）。
- `EffectDef::untargetable`（狙われない）と `set_effect_def_untargetable`。自動の狙い・台本の狙い・CPU の部隊の狙い・対象選びの相手の陣営から外す。範囲の技・味方の補助は今まで通り。
- `Unit::origin`・`TargetSpec::origins`・`same_origin_of`（同じ人物の絞り込み）。
- `Squad::leash_unit`・`leash_radius`（つなぐ）、`Squad::cpu_always`（陣営の `auto_team` に関係なく CPU が動かす）。
- `summon_units`・`dismiss_unit`・`set_unit_origin`・`set_squad_leash`・`set_squad_cpu_always`・`rng_index`。
- 発動条件の Callable：7引数なら7つ目に使い手の番号。6引数の今の呼び元はそのまま。
- Godot 側の口：`summon_units` は `{"squad": 部隊番号, "units": 出た番号}`（失敗は squad -1）。`add_effect_def` の `untargetable`、型の `summon_wave.deferred`、対象選びの `origins`・`same_origin_of`。

## 変えていないもの
- 途中保存の形（版も中身も同じ）。`origin`・`leash`・`cpu_always` は保存に入らず、GDScript が復元のたびに入れ直す（S2 以降）。
- `deploy_reserve`・`withdraw_squad`・`auto_team`。今の召喚の出る場所（探し方は中心を引数にしただけ。試験で前の関数の写しと比べた）。
- 照合値：check_strategy `9d4e0516a15f36f1`、check_determinism `cb28a9fe94cc8b20`。

## 決めたこと（仕様に無い細かい所。変えやすい方を選んだ）
- `summon_units` で置き場所が一部しか見つからないときは、見つかった分だけ出す（1体も出なければ -1）。1回 64 体まで。
- `dismiss_unit` は建物には使えない（建物は今の `retire_fixed_structures`）。
- つないだ部隊の「新しく狙う相手」は、つないだ先から `半径 ＋ 射程 ＋ 相手の体の半径` 以内。戻る先はつないだ先の手前（半径の半分か 1.4 マスの近い方）。
- `same_origin_of` は指定した本人を含めない（「その人以外の同じ人物」）。

## 後の段階への申し送り
- 巻き戻しで「型の数が今より少ない保存」を読む所（S1 §8 の「型は増えるだけ」）は、今の C++ では型の並びが一致しないと読まない。S1 で扱う。

## 確かめたこと
- 新しい C++ 試験 `native/core_tests/summon_skills_native_test.cpp`：54 件すべて合格。既存の core_tests 8 本も合格。
- 新しい Godot 試験 `tests/check_summon_native_bind.gd`：10/0（7引数・6引数の発動条件、Godot からの呼び出し）。
- 既存：check_summon_wave 11/0、check_projectile_arc 9/0、check_orbiting_skill 15/0、check_piercing_rehit 12/0、check_battle_checkpoint 26/0、check_battle_rewind 101/0、check_battle_rewind_lua 88/0、check_battle_hooks 110/0、check_battle_hooks_cast 39/0、check_classic_skill・check_classic_heal 合格、check_battle_objectives_2 50/0、check_save_additive 7/0、check_effect_data 31/0、check_ally_buff_skill 31/0、check_person_follow 11/0、check_structures 合格ほか。
- `.so`・`.dll` を作り直した。作者に Windows での起動確認をお願いする。
