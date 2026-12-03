# 次の敵へ飛び移る連鎖弾

「技を作る…」の「連鎖弾を追加」から、最初の対象への射程、弾速、1回の飛距離、次の敵を探す範囲、追加で飛び移れる回数を設定する。時間軸で弾と命中順を確かめ、技を人材に割り当てて通常戦闘で使う。

![連鎖弾の命中順を下見する](images/chain-shot-editor.png)

## 決めたこと

- 最初に命中した相手の位置から、範囲内のまだ当たっていない敵を探す。近い相手を優先し、距離が同じ場合は戦闘中の番号順にする。追加の上限は0～8回。命中時の状態効果は各相手に一度ずつ適用する。
- 各区間の飛距離は別々に消費する。飛行中の次の対象が倒れた場合や、飛距離が尽きた場合は消える。発射後に発射元が倒れても弾は進む。戦闘終了・地図切り替え時には残りの弾を消す。
- 下見は見本の敵を置いた図。実戦では敵の現在位置や生死で命中順が変わる。
- GDScriptで制作・保存・下見と描画を行い、C++で実戦の移動・命中・状態効果を処理する。Windows用DLLを再構築した。MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。

## 試験

1920×1080の画面で作成と再読込を行い、人材に割り当てた弾が通常戦闘で次の敵へ飛ぶところを確認した。照合値は既存の戦闘の比較用。新しい試験は、実際に選ばれた敵への命中と重複命中がないことなどを確かめる。

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 連鎖弾の飛行・命中 | 15 | 0 | |
| 連鎖弾の制作・通常戦闘 | 19 | 0 | |
| 追尾弾 | 18 | 0 | |
| 跳ね返る弾 | 17 | 0 | |
| 命中時の状態 | 12 | 0 | |
| 戦闘の固定条件比較 | 合格 | 0 | `cb28a9fe94cc8b20` |
| 地図切り替え | 合格 | 0 | `cff916ab0a8e1e91` |
| 戦略 | 合格 | 0 | `dcedb91280542acf` |
| 階段 | 15 | 0 | `13ab8986ad71cb77` |
| 効果 | 22 | 0 | `82ce807572a4cf71` |
| 地形の効果 | 16 | 0 | `e98d8714e5bed192` |
| 動き方 | 20 | 0 | `e451754a4e21329a` |

## Windows用DLL

```text
scons platform=windows target=template_release use_mingw=yes
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `<godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  <godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,<作業場所>\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

## 範囲検査

```text
OK  docs/codex/reports/2026-12-03_chain-shot.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/chain-shot-editor.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_chain_shot.gd（許可：prototypes/09_strategy/tests/check_chain_shot.gd）
OK  prototypes/09_strategy/tests/editor_chain_skill.gd（許可：prototypes/09_strategy/tests/editor_chain_skill.gd）
結果：OK 12 件、NG 0 件
```
