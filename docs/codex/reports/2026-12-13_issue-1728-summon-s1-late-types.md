# 召喚 S1：戦闘の途中で型を足す（#1728）

担当：Claude Duet。仕様：`docs/codex/tasks/BATTLE-SUMMON-SKILLS.md` §8・§9.1・§12 S1。

## 足したもの
- `BattleSim.form_type(兵種ID, 技ID, 人材ID) -> int`：覚醒と同じ鍵（`_awakening_key`）で、同じ鍵は同じ番号を返す。技なし・補正なしは兵種のままの型を返し、足さない。知らない兵種・使えない技は -1。
- 1戦闘 128 件まで（`LATE_TYPE_LIMIT`）。129件目からは -1 を返し、警告は1回だけ。
- 足した型ごとに、効果・移動・かけたときの Lua・命中時の Lua・合図・補助の技・対象選びを、戦闘の始めと同じ関数で結び付ける（始めの処理を「型1つ分」の関数に分けた。始めの動きは変えていない）。
- `signal types_added(first, count)`・`late_type_numbers()`。戦闘画面は `types_added` で描き直し、`RigBattleView` は足した型のモーションの絵も読む。
- 途中保存：足した型があるときだけ `late_types = [[兵種ID, 技ID, 人材ID, 型の番号], …]` を入れる。読み込みは C++ の復元の前に同じ番号で足し直す（地図を替える道の候補でも、替える前に足し直す）。版は上げない（#1482 の開発中の保存方針）。
- C++ `Battle::restore_checkpoint`：保存の型の数が今より少ないときは、保存にある分の型が一致すれば読み、今の型（後から足した型）は残す。多いときは読まない。版は同じ。

## 決めたこと（仕様に無い細かい所。変えやすい方を選んだ）
- `late_types` の1件に4つ目として型の番号を入れた。地図を替えたときに足される建物の型との前後を合わせ、読み込みで記録が正しいか確かめるため。
- 途中で足した型は、始めに無かった耐性・札の名前を増やさない（無い名前は無視）。
- 補助の技・`select_units` を持つ型を、それまで無かった戦闘に足すと、巻き戻しの区切りになる（対象選びの登録が要るため）。
- 人材の鍵は、その人材に本人の補正があるときだけ使う（S3 で広げてよい）。
- 読み込みに失敗したとき、今の戦闘に使われない型が残ることがある（害は無い）。

## 後の段階への申し送り
- 戦闘画面の効果の層（追う弾・光線など）は始めに作るだけなので、始めに無かった種類の技の型を後から足すと、その種類の絵の層が無い。S2・S5 で扱う。
- Lua の古典の部品がある戦闘では、古典の技の型を後から足せない（`add_classic_part` が -1）。候補の道の古典の制限は今まで通り。

## 確かめたこと
- 新しい試験 `tests/check_late_unit_types.gd`：43/0（同じ鍵・-1・128 件と警告、足した型の命中時の Lua と合図、保存→読み込みで同じ番号・同じ結果、壊れた記録・食い違う記録を読まない、足す前の保存へ戻す、巻き戻しの前後の姿、モーションの絵）。
- C++：`summon_skills_native_test.cpp` に 7b（足す前の保存へ戻す・型の少ない戦闘や並びの違う戦闘は読まない）を足した。core_tests 9 本すべて合格。
- 全段階の回帰（§12）：check_summon_wave 11/0、check_summon_skill_editor 23/0、editor_summon_battle_view 5/0、editor_summon_cast_lifecycle 42/0、editor_summon_skill_particles 22/0、check_native_person_transform 9/0、check_battle_awakening_scene 14/0、check_lasting_awakening 14/0、check_awakening_keeps_person_bonuses 11/0、check_battle_hooks 110/0、check_battle_hooks_state 94/0、check_battle_timers 89/0、check_battle_rewind 101/0、check_battle_rewind_lua 88/0、check_target_select_lua 35/0、check_ally_buff_skill 31/0、check_battle_checkpoint 26/0、check_b04_skill_sample 26/0、editor_lua_author_reference 22/0、check_battle_person_query 74/0、check_lua_list_lib 94/0、check_growth_lua 58/0、check_battle_objectives_2 50/0、check_battle_event_entry 74/0、check_save_additive 7/0。
- 照合値は同じ：check_strategy `9d4e0516a15f36f1`、check_determinism `cb28a9fe94cc8b20`。
- `.so`・`.dll` を作り直した。作者に Windows での起動確認をお願いする。
