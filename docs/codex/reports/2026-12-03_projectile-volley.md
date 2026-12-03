# 弾の溜め・連射・硬直

## 1. まとめ

「技を作る…」の追尾弾・貫通弾・跳ね返る弾・連鎖弾で「溜め・連射・硬直を設定する」をオンにすると、発射までの時間、発射数、各発射の間隔、撃ち終わったあとの硬直を設定できる。発射の印をクリックして、最後に発射した弾の軌道と現在の段階を下見する。

![発射時刻と硬直を編集する](images/projectile-volley-editor.png)

## 2. 決めたこと

- 初めに対象を決め、各発射の直前にその相手が生きていて射程内か確認する。相手が条件から外れると未発射分を中断し、すでに飛んでいる弾は元の弾種の規則で進む。術者が倒れた場合、地図切替・戦闘終了の場合も残りの連射を片付ける。
- 最終発射または中断から、硬直と元の攻撃間隔を別々に数える。硬直中は移動の指示も待つ。使用者の足元に残弾の点、硬直中は短い線を出す。
- 発射数は1～8。間隔は0.1～5秒、溜め・硬直はそれぞれ0～10秒。発射は開始からの合計時間を戦闘の刻みに切り上げる。下見は標準の毎秒30刻みで表示。
- 旧データと、設定をオフにした技には新しい設定を保存しない。状態異常に応じた中断の追加は後続で扱う。

## 3. 試験

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 4弾種・絶対時刻・中断・硬直・片付け | 16 | 0 | |
| 制作・再読込・通常戦闘（1920×1080） | 22 | 0 | |
| 追尾・貫通・反射・連鎖の既存計算 | 63 | 0 | |
| 上記4弾種と設置技の制作・通常戦闘 | 83 | 0 | |
| 戦闘の固定条件比較 | 合格 | 0 | `cb28a9fe94cc8b20` |
| 地図切り替え | 合格 | 0 | `cff916ab0a8e1e91` |
| 戦略 | 合格 | 0 | `dcedb91280542acf` |
| 階段 | 15 | 0 | `13ab8986ad71cb77` |
| 効果 | 22 | 0 | `82ce807572a4cf71` |
| 地形の効果 | 16 | 0 | `e98d8714e5bed192` |
| 動き方 | 20 | 0 | `e451754a4e21329a` |

画面から保存した追尾弾は開始から11・21・32刻みで発射し、50刻み（最終発射から18刻み）で硬直を終えた。

1. 「技を作る…」→「追尾弾を追加」→「溜め・連射・硬直を設定する」をオンにする。
2. 射程と発射時刻を変え、下見の印をクリックして「溜め」「発射」「硬直」を見比べる。
3. 人材に割り当てて保存し、通常の戦闘画面で残弾の点と発射間隔を見る。

## 4. 変更・組み立て

GDScriptで設定の読み書き、下見と戦闘中の表示を追加。C++は発射待ち・発射・硬直を処理し、`get_projectile_volleys()` の6整数（使用者、対象、開始刻み、次の発射刻み、残弾、硬直終了刻み）を表示用に返す。Windows用DLLの組み立ては MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。

作業元 `80d985c`、作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-projectile-volley-dec03`。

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

## 5. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_projectile-volley.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/2026-12-03_reference-capability-inventory.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/projectile-volley-editor.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_projectile_volley.gd（許可：prototypes/09_strategy/tests/check_projectile_volley.gd）
OK  prototypes/09_strategy/tests/editor_projectile_volley.gd（許可：prototypes/09_strategy/tests/editor_projectile_volley.gd）
結果：OK 14 件、NG 0 件
```
