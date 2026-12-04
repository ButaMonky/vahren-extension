# #564 技の発動条件をLuaで書く

## 1. まとめ

技に「発動条件のLua」を保存できます。たとえば対象の体力が半分を下回ったときだけ回復する条件は次の形で書けます。

~~~lua
return target_hp() < target_max_hp() * 0.5
~~~

`caster_hp()` と `caster_max_hp()` は使う側の現在体力と最大体力を読みます。`target_hp()` と `target_max_hp()` は候補になった相手を、`battle_tick()` は戦闘の経過刻みを読みます。「試す」ではこれらの値を変えて発動できるか確かめます。

![回復技のLuaを試した画面](images/2026-12-04_skill-cast-lua.png)

## 2. 決めたこと

- 射程・対象・再使用時間の判定を通った後、発動の直前に条件を調べます。攻撃の対象と回復の候補は既存の戦闘処理で決めます。
- `false` ならその刻みは発動を見送り、再使用時間を消費しません。開始した連射や範囲技の連続発動は最後まで進めます。
- 真偽値以外、異常終了、命令数超過ではその発動を行いません。エラーを本文ごとに一度警告し、条件が再び成立すれば発動できます。構文に誤りがある本文は編集画面で保存を止めます。
- 途中保存の照合にLua本文と、対応する戦闘ライブラリかどうかを含めます。Luaの実行状態をファイルに追加しません。
- Windowsの戦闘DLLを更新します。古いライブラリで新規戦闘を開くと警告を出し、条件なしで技が進む従来の処理を使用します。Linux同梱版の再組み立ては #475 の担当範囲です。

## 3. 確認の手順

1. 戦略地図の「技を作る」から回復技を追加し、「条件を書く…」を押す。
2. 例を入力して、対象の体力を50、次に49、最大体力を100として「試す」。
3. 保存して開き直し、本文を確認する。
4. 人材に割り当て、戦闘で傷ついた味方への発動を確かめる。

実装前の専用試験では、条件が偽の刻みに範囲技が発動することを再現しました。実画面の試験は入口がないため成功2件、失敗1件でした。正しい本文の保存・再読込、空欄に戻す操作、エラー時の表示を1920×1080で確認しました。

## 4. 作業場所

`codex/skill-cast-lua`。開始コミット `41b6f71f2358d473e6acb675a84ddbefb24a80b2`。C++の中心に発動直前の条件を追加し、Godot側は `step_author_lua` で既存の周期効果と技の条件を一刻みごとに渡します。

本線の #570・#572 を取り込んだ 5e16d32 で試験しました。

## 5. 組み立て

MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 の 27d9dd23。Windows DLL を次のコマンドで組み立てました。

~~~text
scons platform=windows target=template_release use_mingw=yes
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared godot\battle_native.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-skill-cast-lua-dec04\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-skill-cast-lua-dec04\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-skill-cast-lua-dec04\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
~~~

DLLの SHA-256 は FA98D35CBC9C4DE6F9D5311F8E5378EC34BD0F3FB3DB018D4815E05714544957。

独立した確認で、旧APIに空のコールバックを渡す場合の復帰処理を確認しました。初回のDLLは修正前のオブジェクトを使っていてこの試験で失敗し、作り直したDLLで合格しました。

## 6. 試験と計測

技の発動条件の専用試験は計測込みで成功22、失敗0。構文と真偽値以外の戻り値、命令数超過、手動・自動の発動、味方回復、周期Luaとの同時使用、途中保存を確認しました。

128人の術者と128人の敵を置き、180刻みを5回実行した1刻みの平均時間の中央値です。射程外の比較盤面と射程内で条件が偽の盤面は候補を調べる処理も違うため、この差にはLuaと射程内の判定の両方が含まれます。

~~~text
発動条件Lua計測 128術者＋128敵、180刻み×5回、1刻みの中央値: 射程外・Luaなし 0.105 ms / 射程内・常に偽 1.267 ms
~~~

Windowsの1920×1080実画面で成功13、失敗0。旧版1の実物の途中保存も刻み45、照合値 bbadf5a75e2e2b1a で開きました。

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| check_skill_cast_lua | 20 | 0 |  |
| check_extended_skill_hit_lua | 24 | 0 |  |
| check_effect_period_lua_status | 22 | 0 |  |
| check_battle_checkpoint | 26 | 0 |  |
| check_durable_map_switch | 37 | 0 |  |
| check_determinism | 合格 | 0 | cb28a9fe94cc8b20 |
| check_switch | 合格 | 0 | cff916ab0a8e1e91 |
| check_strategy | 合格 | 0 | dcedb91280542acf |
| check_climb | 15 | 0 | 13ab8986ad71cb77 |
| check_effects | 22 | 0 | 82ce807572a4cf71 |
| check_terrain_effects | 16 | 0 | e98d8714e5bed192 |
| check_move_types | 20 | 0 | e451754a4e21329a |

## 7. 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-564-skill-cast-lua.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_skill-cast-lua.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/skill_cast_lua.gd（許可：prototypes/09_strategy/scripts/skill_cast_lua.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_skill_cast_lua.gd（許可：prototypes/09_strategy/tests/check_skill_cast_lua.gd）
OK  prototypes/09_strategy/tests/editor_skill_cast_lua.gd（許可：prototypes/09_strategy/tests/editor_skill_cast_lua.gd）
結果：OK 13 件、NG 0 件
~~~
