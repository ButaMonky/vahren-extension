# 地図の外周で跳ね返る弾

## 1. まとめ

戦略の「技を作る…」で跳ね返る弾を作れる。射程・速さ・総飛距離・跳ね返りの上限を調整する。軌道の下見を前後に動かして曲がる場所を確認し、人材に割り当てて通常戦闘で使える。

![跳ね返る弾の軌道を下見する](images/ricochet-shot-editor.png)

| 項目 | 結果 |
| --- | --- |
| 外周と角 | 地図の端で反射し、角は二方向を反転して1回と数える。同じ刻みの残り距離も進む |
| 地図の内側 | 歩くための通行判定が不可のマスと足場のないマスで消える。障害と敵に同時に触れる場合は障害で止まる |
| 命中と距離 | 反射前後の距離を合計する。最初に触れた対象に一度だけ命中し、選んだ状態効果も適用 |
| 制作と表示 | 回数は0～8回、初期値2回。作品を開き直して通常戦闘に持ち込み、弾の向きと座標を描く |

## 2. 変更したファイル

- `combat_skill.gd` と `strategy/combat_skill_editor.gd` に保存・検査・軌道の下見を追加。
- `battle_view.gd` は貫通弾と跳ね返る弾の描画を共用する。
- `native/core/battle_core.cpp`、`battle_core.h`、`native/godot/battle_native.cpp`、`battle_native.h` に反射・命中計算と `get_ricochet_shots()` を追加。Windows用DLLを更新。
- `check_ricochet_shot.gd` と `editor_ricochet_skill.gd` に確認を追加。

## 3. 試験

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 反射・距離・命中・状態効果 | 17 | 0 | |
| 制作・保存・通常戦闘（1920×1080で起動） | 14 | 0 | |
| 貫通弾の戦闘表示 | 6 | 0 | |
| 命中時の状態 | 12 | 0 | |
| 決定性の比較 | 合格 | 0 | `cb28a9fe94cc8b20` |
| 地図切り替え | 合格 | 0 | `cff916ab0a8e1e91` |
| 戦略 | 合格 | 0 | `dcedb91280542acf` |
| 階段 | 15 | 0 | `13ab8986ad71cb77` |
| 効果 | 22 | 0 | `82ce807572a4cf71` |
| 地形の効果 | 16 | 0 | `e98d8714e5bed192` |
| 動き方 | 20 | 0 | `e451754a4e21329a` |

組み立て前は旧DLLに弾の取得機能が無いことを確認し、組み立て後に上の試験を一括で実行した。法則の試験は複数の種で発射し、命中の規則が種に関係なく守られることを確認した。

## 4. 画面で確かめる

1. 戦略地図の「技を作る…」で「跳ね返る弾を追加」を選ぶ。
2. 総飛距離と回数を変えて再生位置を前後に動かす。
3. 人材に割り当てて保存し、通常戦闘で使う。

下見は空の小さな地図の模式図。戦闘では地形と対象の移動によって軌道が途中で終わる。作業元は `97e822f`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-ricochet-shot-dec03`。

## 5. Windows用DLL

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。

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

## 6. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_ricochet-shot.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/ricochet-shot-editor.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_ricochet_shot.gd（許可：prototypes/09_strategy/tests/check_ricochet_shot.gd）
OK  prototypes/09_strategy/tests/editor_ricochet_skill.gd（許可：prototypes/09_strategy/tests/editor_ricochet_skill.gd）
結果：OK 12 件、NG 0 件
```
