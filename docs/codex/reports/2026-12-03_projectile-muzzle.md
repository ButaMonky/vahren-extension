# 弾の発射の光を骨に結び付ける

## 1. まとめ

4種類の弾の「発射の光を骨につける」で、人材の骨を選び、骨からのずれをピクセルで入力する。手前・奥の下見に出る印が発射演出の位置。連射では実際に出た弾ごとに、その刻みの位置と向きに合わせて光を出す。

![技エディターで発射の骨を選ぶ](images/projectile-muzzle-editor.png)

![高い戦場で発射の光を確かめる](images/projectile-muzzle-battle.png)

## 2. 決めたこと

- 公開した設定は `projectile_muzzle` の骨IDと骨基準のX・Y各±128px。別の人材へ同じ技を割り当てても骨のIDは保持する。素材に骨が無ければ、戦闘の通常の弾の位置から光る。
- 描画は戦場の高さ、飛行時の高さ、手前・奥と左右反転を使用。実際に発射した位置に光を残す。C++で使う弾の起点・軌道・命中計算は従来の座標を使用する。指定した骨を衝突計算の起点にする作業は別に残る。
- ネイティブの `get_projectile_launches()` はその刻みで発射した使用者、弾種、地図のX・Y、方向のX・Yを順に返す。戦闘の刻みごとにビューが受け取り、本体と同じ描画フレームの姿勢から光を置く。
- 作業元 `d97c5f9`、作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-skill-muzzle-dec03`。MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）でWindows用DLLを組み立てた。

## 3. 試験

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 4弾種の発射、中断、表示と戦闘の計算 | 19 | 0 | |
| 制作・保存・通常戦闘（1920×1080） | 27 | 0 | |
| 既存の連射の計算 | 16 | 0 | |
| 既存の連射の制作 | 21 | 0 | |
| 戦闘の固定条件比較 | 合格 | 0 | `cb28a9fe94cc8b20` |
| 地図切り替え | 合格 | 0 | `cff916ab0a8e1e91` |
| 戦略 | 合格 | 0 | `dcedb91280542acf` |
| 階段 | 15 | 0 | `13ab8986ad71cb77` |
| 効果 | 22 | 0 | `82ce807572a4cf71` |
| 地形の効果 | 16 | 0 | `e98d8714e5bed192` |
| 動き方 | 20 | 0 | `e451754a4e21329a` |

1. 「技を作る…」で弾を追加し、人材を選ぶ。
2. 「発射の光を骨につける」をオンにし、骨とずれを入力。手前・奥で黄色い位置の印を見比べる。
3. 人材に割り当てて保存し、通常の戦闘で発射時の光と弾を確認する。

## 4. Windows用DLL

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
OK  docs/codex/reports/2026-12-03_projectile-muzzle.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/projectile-muzzle-battle.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/projectile-muzzle-editor.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/rig_battle_view.gd（許可：prototypes/09_strategy/scripts/rig_battle_view.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_projectile_muzzle.gd（許可：prototypes/09_strategy/tests/check_projectile_muzzle.gd）
OK  prototypes/09_strategy/tests/editor_projectile_muzzle.gd（許可：prototypes/09_strategy/tests/editor_projectile_muzzle.gd）
結果：OK 14 件、NG 0 件
```
