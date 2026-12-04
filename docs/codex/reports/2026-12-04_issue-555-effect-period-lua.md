# #555 状態効果の周期Lua

「効果を作る」の「周期のLua」からLuaを直接編集できます。作品の効果定義と一緒に保存します。「試す」では体力、最大体力、重なり数、戦闘の刻みを指定して、Luaが要求した体力の変化を表示します。戦闘中の耐性や体力の上限は戦闘側で処理します。

~~~lua
if hp() == max_hp() and effect_stacks() == 1 and battle_tick() == 30 then
    damage(8)
elseif hp() < max_hp() then
    heal(3)
end
~~~

![周期のLuaで体力が3回復する下見](images/2026-12-04_effect-period-lua.png)

## 決めたこと

- 周期で働くLuaからは、効果の対象自身に回復かダメージを1回指定できます。複数の効果は同じ周期処理の開始時点の体力を読みます。効果の時間、重なり方、耐性と、Luaを設定していない効果の計算には従来の処理を使います。
- 実行エラー、不正な値、命令数超過ではそのLuaからの体力変更を適用しません。試験では未定義関数、無限大、命令数超過の警告を意図的に出し、体力が維持されることを確認しました。
- 戦闘の途中保存からは次の周期で再開します。Lua本文や実行可否が変わった環境では、この機能を使う途中保存の再開を拒否します。版1の実物の途中保存は刻み45で復元され、照合値は bbadf5a75e2e2b1a でした。
- ネイティブの配布物はWindows版DLLを更新しました。Linux版のビルドは未実施です。新しいネイティブ関数がない環境で初めから戦闘を始める場合は、警告を表示して従来の周期の数値を使います。
- 他のユニットや地形を変える周期関数と、Luaで能力補正の値を計算する機能は今後の拡張です。

## 組み立て

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 の 27d9dd23、Godot 4.7.2。組み立て済みの同一SDKのアーカイブを使い、プロジェクトのネイティブコードをWindows向けに組み立て直しました。アーカイブの SHA-256 は作業の前後で一致しました。

~~~text
scons platform=windows target=template_release use_mingw=yes build_library=no
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
Compiling shared core\battle_checkpoint.cpp ...
Compiling shared core\battle_core.cpp ...
Compiling shared core\layer_core.cpp ...
Compiling shared core\paint_core.cpp ...
Compiling shared core\terrain_mesh.cpp ...
Compiling shared core\ma_impl.c ...
Compiling shared godot\audio_native.cpp ...
Compiling shared godot\auto_placement_native.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\layer_native.cpp ...
Compiling shared godot\paint_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
Compiling shared godot\terrain_native.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-scenario-lua-534\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-scenario-lua-534\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-scenario-lua-534\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
~~~

DLLの SHA-256 は 47E77E804CA987B000B683659F22D922D4BEDEE0439B60F13880C12597B90355。

## 確認

組み込む前のDLLで専用試験の入口が失敗し、新しいDLLで成立することを確認しました。1920×1080のWindows画面で「試す」の座標をクリックし、Luaの回復結果が画面に表示され、保存した本文が一致しました。

~~~text
状態効果の周期Lua　成功 20、失敗 0
~~~

Godotのまとめ試験で指定した15本が通り、照合値7本が一致しました。

~~~text
check_effect_period_lua  成功 18  失敗 0
check_battle_checkpoint  成功 26  失敗 0
check_durable_map_switch  成功 37  失敗 0
check_skill_hit_lua  成功 39  失敗 0
check_strike_hit_lua  成功 9  失敗 0
check_terrain_lua_effects  成功 16  失敗 0
check_scenario_effect_defs  成功 13  失敗 0
check_scenario_effect_binding  成功 10  失敗 0
check_determinism  成功 合格  失敗 0  cb28a9fe94cc8b20
check_switch  成功 合格  失敗 0  cff916ab0a8e1e91
check_strategy  成功 合格  失敗 0  dcedb91280542acf
check_climb  成功 15  失敗 0  13ab8986ad71cb77
check_effects  成功 22  失敗 0  82ce807572a4cf71
check_terrain_effects  成功 16  失敗 0  e98d8714e5bed192
check_move_types  成功 20  失敗 0  e451754a4e21329a
~~~

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-555-effect-period-lua.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_effect-period-lua.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/effect_data.gd（許可：prototypes/09_strategy/scripts/effect_data.gd）
OK  prototypes/09_strategy/scripts/effect_period_lua.gd（許可：prototypes/09_strategy/scripts/effect_period_lua.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_effect_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_effect_editor.gd）
OK  prototypes/09_strategy/tests/check_effect_period_lua.gd（許可：prototypes/09_strategy/tests/check_effect_period_lua.gd）
結果：OK 12 件、NG 0 件
~~~
