# 合図 HA：C++ の最小の追加（#1668、Claude Duet）

仕様書 `docs/codex/tasks/BATTLE-HOOKS.md` §5・§9 HA。基準 `prototypes-02-09` bc163598、ブランチ `claude-duet/1668-hooks-native`。作者が就寝中で「自分で進めて」と任されたので、仕様のとおりに作り、書かれていない点はおすすめで決めました（下）。

## 変えたこと
- `native/core/battle_core.h`・`battle_core.cpp`
  - 出来事 `EV_CAST = 7`（技を使った。a=使った人 b=狙った相手か -1、cast_profile=技の型）と `EV_ENDURE = 8`（踏みとどまった。a=その人 b=状態の番号）。
  - 型の印 `UnitType::notify_cast` と `set_unit_type_notify_cast(type, on)`。`EV_CAST` は `start_attack`（原作式の技は撃てたときだけ、連射は始めの1回、召喚は数の上限で止まるときは出さない）・`resolve_ally_heals`・`resolve_ally_buffs` で、型に印があるときだけ出す。
  - 状態の欄 `EffectDef::endure`。`kill` の先頭で、建物でなく生きている人に `endure` の状態があれば（状態の番号の小さい順の最初の1つ）1重減らし（0 なら補正ごと外す）、体力1で残して `EV_ENDURE` を出し、倒さずに戻る。倒れた地点も立てない。`adjust_hp` は実際に変わった量を返す。
  - `EXPIRE_NEVER` と `apply_effect(unit, def, stacks, permanent = false)`。permanent なら時間で切れない。`remove_effect` では外れる。
- `native/godot/battle_native.*`：`set_unit_type_notify_cast`・`set_effect_def_endure`、`apply_effect` の4つ目の引数（既定 false）、`add_effect_def` の辞書の `"endure"`。
- `bin/libbattle.linux.x86_64.so`・`bin/libbattle.windows.x86_64.dll` を作り直した（`tools/build_native.sh`、godot-cpp 4.5、mingw-w64）。SConstruct は変えていない。
- 途中保存の形と版は変えていない（`expire_tick` は今も保存している。`notify_cast`・`endure` は定義なので保存しない）。ただし `battle_checkpoint.cpp` の読み込みで、同じ戦闘へ読み込むときは今の `notify_cast`・`endure` を残すようにした（`target`・`classic_skill` などと同じ扱い。これが無いと巻き戻しで消える）。空の戦闘へ読み込んだときは、GDScript が `set_unit_type_notify_cast`・`set_effect_def_endure` で登録し直す（H3 で行う）。

## 決めたこと
1. `EV_CAST` の cast_profile は、本人の型で使ったときも型の番号を入れる（-1 にしない）。GDScript 側が「どの技か」をいつも引けるように。
2. `EV_CAST` は技を始める前（命中・回復・補助の出来事より前）に並べる。§3.1 の「決まった順」で「技を使った」が「攻撃を当てた」より先に動くように。
3. 補助の技の「狙った相手」は、選んだ人の先頭（指定技で相手を指定したときはその人）。

## 試験
| 試験 | 結果 |
|---|---|
| 新規 `native/core_tests/battle_hooks_native_test.cpp`（攻撃・連射・回復・補助・台本の予約・召喚の上限・普通の兵、踏みとどまる2重・補正・建物・adjust_hp、時間で切れない状態の 3600 秒・重ねがけ・途中保存の往復と版・remove_effect） | 成功、失敗 0 |
| 既存の core_tests 7本（arrive_facing・classic_battle・classic_shot・friendly_fire・skill_seal_hp・target_select・unit_growth） | すべて成功 |
| 照合値（check_determinism・check_switch・check_strategy `9d4e0516a15f36f1`・check_climb・check_effects・check_terrain_effects・check_move_types） | すべて今までと同じ |
| §9 の回帰と合図・原作式の技の試験（check_battle_timers 89・check_battle_rewind 101・check_battle_rewind_lua 88・check_skill_hit_lua 39・check_extended_skill_hit_lua 50・check_target_select_lua 35・check_ally_buff_skill 31・check_growth_lua 58・check_summon_wave 11・check_battle_awakening_scene 14・check_battle_checkpoint 26・check_battle_objectives_2 50・check_b04_skill_sample 26・check_battle_hooks 110・check_battle_event_entry 74・check_rewind_bomb_sample 39・check_classic_skill 136） | すべて成功、失敗 0 |

## 残り
- 作者の Windows での起動確認（.dll を作り直したため）。
- H3（GDScript 側：合図「技を使った」「踏みとどまった」と常に効く技の `statuses`）。
