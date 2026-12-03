# 地面に残る技

## 1. まとめ

戦略地図の「技を作る…」で、敵の足元に設置し、範囲にいる敵へ周期的に当たる技を作れる。射程・半径・時間・間隔と、命中時の状態効果を設定する。時間の印をクリックすると、その判定の下見へ移る。

![地面に残る技の範囲と判定時刻](images/ground-skill-editor.png)

## 2. 決めたこと

- 発動時の敵の位置に固定し、その瞬間と指定の周期に判定する。終了と同じ時刻には判定しない。通常の兵種の攻撃間隔で再発動する。
- その時点で円と体が触れた敵に当たり、範囲から出たり再び入ったりすると次の判定に反映される。飛行した敵も対象。景観物には既存の範囲攻撃と同じ扱いを使う。
- 設置した人材が戦闘不能になっても、床は期限まで残る。地図切り替え・戦闘終了では片付ける。
- C++が判定し、描画は `get_ground_fields()` を読む。実戦では円を地面の高さに合わせて描く。技の下見は同じ刻みで判定時刻を計算する。

## 3. 確認

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 設置・出入り・周期・片付け・景観物 | 11 | 0 | |
| 画面で制作・再読込・通常の戦闘画面 | 24 | 0 | |
| 範囲技 | 20 | 0 | |
| 範囲技の制作 | 12 | 0 | |
| 連鎖弾 | 15 | 0 | |
| 連鎖弾の制作と戦闘 | 19 | 0 | |
| 景観物 | 17 | 0 | |
| 戦闘の固定条件比較 | 合格 | 0 | `cb28a9fe94cc8b20` |
| 地図切り替え | 合格 | 0 | `cff916ab0a8e1e91` |
| 戦略 | 合格 | 0 | `dcedb91280542acf` |
| 階段 | 15 | 0 | `13ab8986ad71cb77` |
| 効果 | 22 | 0 | `82ce807572a4cf71` |
| 地形の効果 | 16 | 0 | `e98d8714e5bed192` |
| 動き方 | 20 | 0 | `e451754a4e21329a` |

1. 「技を作る…」→「地面に残る技を追加」で、半径や判定の間隔を変える。
2. 下見の判定の点を押し、前後の時刻を行き来する。
3. 人材に割り当てて通常戦闘を開き、敵の位置に円が出て消えるまでを見る。

## 4. 変更と組み立て

- 技の保存・検査・下見と、戦闘の表示・景観物への範囲判定の受け渡しを追加。
- C++に範囲・有効期限・周期と描画用の読み取りを追加し、Windows用DLLを組み立てた。MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。
- 作業元は `f09b8d0`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-ground-skill-dec03`。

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
OK  docs/codex/reports/2026-12-03_ground-skill.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/ground-skill-editor.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_ground_skill.gd（許可：prototypes/09_strategy/tests/check_ground_skill.gd）
OK  prototypes/09_strategy/tests/editor_ground_skill.gd（許可：prototypes/09_strategy/tests/editor_ground_skill.gd）
結果：OK 13 件、NG 0 件
```
