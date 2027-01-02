# TASK-3296　未使用の地面画像の合成を省略

#3296 #228。描画高速化Codex。起点43332dab、仕様968f6442、codex/terrain-atlas-demand。独立静的レビューで取り込み阻害点なし。

区画の上面をスクリプトで作る経路では旧模様を読まない。C++の旧模様は初回参照で区画単位に生成し、生成済みの区画は従来どおり部分更新。初回参照側に合成の時間が移る。読み出し同士の初回生成を排他し、更新と読み出しは従来どおり直列。参照は再設定をまたげない。岸・深度・更新範囲・ゲーム規則・ステージは変更なし。

Godot 4.7.2。check_terrain_atlas_lazy は先読みと初回参照前の更新、再設定と端の区画、岸とマスクを比較。旧ローカル、新ローカルと新本線で128件、照合値2065300834。決定性も一致。

AMD Radeon Graphics Vulkan、竹林・風の通う竹垣、移植兵2000体、夜、1920×1080、倍率0.5。ローカル用の独立環境で戦闘を1刻み後に止め、中央の32×32を高さ8上下、地形種類を草地等へ置換し復帰。最初の往復を除く各方向5回の変更開始から描画終了通知までの中央値。種類変更229.49→151.59ms、復帰151.41→136.20ms。高さ上昇175.69→170.16ms、下降167.01→169.05ms。1マス種類往復の中央値57.19→57.34ms。小範囲の短縮や30fps維持は未確認。次の戦闘計算は含まない。

ローカル用の同じ変更で時間列を固定し、2000体乱戦・カメラ移動と128件破壊を検査。画面39枚と深度等28件が従来版と全バイト一致。

Windows用本線DLL SHA256 57A1652EACB38E65A9CE119247D4D477AE7A730C1E0516E29A8967A48192AE2F。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 27d9dd2。nativeで実行、絶対パス省略。

```
scons platform=windows target=template_release use_mingw=yes
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\terrain_mesh.cpp ...
Compiling shared godot\dense_fx.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\terrain_native.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o libbattle.windows.x86_64.dll core\audio_engine.o core\audio_loop_source.o core\battle_army_tactics.o core\battle_attack_ai.o core\battle_checkpoint.o core\battle_classic.o core\battle_combat.o core\battle_combat_ex.o core\battle_combat_vt.o core\battle_core.o core\battle_damage.o core\battle_effects.o core\battle_move_style.o core\battle_movement.o core\battle_pathfind.o core\battle_shot_block.o core\battle_shots.o core\battle_squad_ai.o core\battle_summon.o core\battle_support.o core\battle_tactics.o core\battle_tactics_classic.o core\battle_tactics_ex.o core\battle_terrain.o core\battle_under.o core\battle_unit.o core\classic_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\battle_native_classic.o godot\battle_native_read.o godot\battle_native_skills.o godot\battle_native_terrain.o godot\battle_native_types.o godot\dense_fx.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,liblibbattle.windows.x86_64.a Linking Shared Library libbattle.windows.x86_64.dll ...
scons: done building targets.
CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20
同じ種で同じ結果：はい
別の種で違う結果：はい
```
