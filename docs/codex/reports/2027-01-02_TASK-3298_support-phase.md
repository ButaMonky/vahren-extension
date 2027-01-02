# TASK-3298　攻撃後の治療候補を再集計

#3298 #3290 #228。描画高速化Codex。起点547f1d9d、仕様14f375b2。独立静的レビューで取り込み阻害点なし。

攻撃・飛び道具・状態回復で候補が変化するため、味方支援の直前に改めて治療可能な状態を陣営別に集計。単体は負値、全体はゼロを含める。支援中の追加付与は既存の記録経路、治療後に残る候補は従来の判定で除外する。支援後に解除する。台本など従来除外していた経路では使わない。本線固有の支援制限も維持。

本線用DLL、Godot 4.7.2で check_auto_triage、check_classic_heal、check_classic_heal_stat、check_attack_ai、check_ally_heal、check_ally_buff_skill、check_issue_1792_area_heal_target、check_contact_heal、check_determinism 合格。

独立したローカル版で竹林の移植兵2000体戦。304刻み後に128件の破壊を投入。計測版で候補なしと判定した探索も従来どおり実行し、510刻みの18764件で候補見落とし0。305～480刻みで代替技9873件と発動時747件の省略対象の探索が平均1.72ms/刻み、再集計0.04ms/刻み。計測中の実行環境に依存し、全体の短縮量ではない。510刻みの位置、HP、生死、通行、部隊目標と命令が従来と一致。AMD Radeon Graphics Vulkanの固定時間列で窓切替23回、621フレーム、画面39枚・深度等28件が従来と全バイト一致。安定30fps未達。本線の速度向上幅は未計測。

Windows用本線DLL SHA256 4ED7DF1B5D4C3A961F5C27138680785DE4C0DF949A9511F4750BD96F8D1F9BC3。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 27d9dd2。nativeで実行、絶対パス省略。

```
scons platform=windows target=template_release use_mingw=yes
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_classic.cpp ...
Compiling shared core\battle_core.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o libbattle.windows.x86_64.dll core\audio_engine.o core\audio_loop_source.o core\battle_army_tactics.o core\battle_attack_ai.o core\battle_checkpoint.o core\battle_classic.o core\battle_combat.o core\battle_combat_ex.o core\battle_combat_vt.o core\battle_core.o core\battle_damage.o core\battle_effects.o core\battle_move_style.o core\battle_movement.o core\battle_pathfind.o core\battle_shot_block.o core\battle_shots.o core\battle_squad_ai.o core\battle_summon.o core\battle_support.o core\battle_tactics.o core\battle_tactics_classic.o core\battle_tactics_ex.o core\battle_terrain.o core\battle_under.o core\battle_unit.o core\classic_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\battle_native_classic.o godot\battle_native_read.o godot\battle_native_skills.o godot\battle_native_terrain.o godot\battle_native_types.o godot\dense_fx.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,liblibbattle.windows.x86_64.a Linking Shared Library libbattle.windows.x86_64.dll ...
scons: done building targets.
CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20
同じ種で同じ結果：はい
別の種で違う結果：はい
```
