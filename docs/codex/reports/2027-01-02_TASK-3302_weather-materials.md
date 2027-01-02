# TASK-3302　地形変更後の降水用素材の分類

地形番号の使用状況を毎回C++で集計し、使われている素材だけを従来どおり分類。地形上書き、反射・タグなどの変更後も古い分類は保持しない。屋根、橋床、穴、波紋の扱いを維持。旧DLL・空の番号・長さ違いなどは従来経路。

ローカル別コピーで竹林の移植兵2000体、素材193種類中3種類使用。同一の新DLLを使い全件分類と使用分だけの分類を交互に実行。初回を除く40回の接触面データ作成中央値4.940→0.537ms、40回とも短縮。全41回の出力一致。屋根の計算や描画を含まない。実際の短縮量は地形の種類や負荷に依存する。128件破壊を含む固定時間列621フレーム、窓切替23回、画面39枚、深度等28件が従来版と全バイト一致。安定30fps未達。

独立静的レビュー済み。ローカル旧DLLでも新スクリプトで接触面3条件合格。本線用DLL、Godot 4.7.2 check_weather_render はheadless 106件、AMD Radeon Graphics Vulkan 112件合格。check_determinism 合格。

Windows用本線DLL SHA256 2524A2ED40100867C4FECDAC458FFBAA2DE41E30E6DCE647D607B10CE6C316A2。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 27d9dd2。nativeで実行、絶対パス省略。

```
scons platform=windows target=template_release use_mingw=yes
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared godot\register_types.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o libbattle.windows.x86_64.dll core\audio_engine.o core\audio_loop_source.o core\battle_army_tactics.o core\battle_attack_ai.o core\battle_checkpoint.o core\battle_classic.o core\battle_combat.o core\battle_combat_ex.o core\battle_combat_vt.o core\battle_core.o core\battle_damage.o core\battle_effects.o core\battle_move_style.o core\battle_movement.o core\battle_pathfind.o core\battle_shot_block.o core\battle_shots.o core\battle_squad_ai.o core\battle_summon.o core\battle_support.o core\battle_tactics.o core\battle_tactics_classic.o core\battle_tactics_ex.o core\battle_terrain.o core\battle_under.o core\battle_unit.o core\classic_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\battle_native_classic.o godot\battle_native_read.o godot\battle_native_skills.o godot\battle_native_terrain.o godot\battle_native_types.o godot\dense_fx.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,liblibbattle.windows.x86_64.a Linking Shared Library libbattle.windows.x86_64.dll ...
scons: done building targets.
CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20
同じ種で同じ結果：はい
別の種で違う結果：はい
```
