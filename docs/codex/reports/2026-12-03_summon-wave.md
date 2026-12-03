# 技エディターで召喚を作る

## 1. まとめ

「技を作る…」で召喚する兵種、一度に呼ぶ人数、術者ごとの生存上限、射程、溜め時間を設定できる。時間を前後に動かすと、溜めと召喚の刻みを下見できる。人材に割り当てて保存し、再読込後の通常戦闘で召喚した兵を選べる。

| 確認したこと | 結果 |
| --- | --- |
| 制作と再読込 | 兵種名から選び、保存後も同じ兵種と数値が残る。存在しない兵種と範囲外の数を検出する |
| 同時発動と空きマス | 術者番号順に、近い輪から行・列の順で配置。足場なし、通行不可、既存の兵の体が重なる場所を避ける |
| 生存上限 | 術者ごとに数え、空きと上限の範囲で呼ぶ。倒れた兵の番号は再利用しない |
| 戦闘画面 | 増えた槍兵のボーン画像、ミニマップの印、部隊の選択を確認 |
| 戦後 | 元の出撃部隊だけを戦略の生き残りとして記録する |

## 2. 決めたこと

- 溜めの途中で術者が倒れるか地図が変わると中断する。すでに出た兵は戦闘の勝敗に参加する。戦闘終了後は戦略の兵数に加えない。
- 空きがなければ召喚できず、次の発動まで通常の間隔を使う。同じ種で番号と配置を再現できる。
- 下見は呼ぶ人数と発動時刻を示す。実戦で立つ場所は、その刻みの足場と残っている部隊から決まる。
- 召喚兵は戦闘に参加するが、追加の召喚は使わない。Windowsで実戦を確認した。Linux用の戦闘ライブラリは未更新。

## 3. 試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `check_summon_wave` | 11 | 0 |
| `check_summon_skill_editor` | 19 | 0 |
| `editor_summon_battle_view`（実画面） | 5 | 0 |
| 既存の範囲技・追尾弾・ボーン描画 | 39 | 0 |

実画面の最初の試験では、C++が描画サーバーへ直接設定した表示数を、MultiMeshリソースのローカル値から読んでいた。描画サーバーの実際の表示数で確認し、二つ増えた。既存の範囲技と追尾弾の試験は、終了時に戦闘の音声が残ることがあった。試験の終了時に画面更新を止め、音声の停止を待ってからシーンを破棄した。命中条件と期待値は同じ。

| 既存の照合 | 値 |
| --- | --- |
| `check_determinism` | `cb28a9fe94cc8b20` |
| `check_switch` | `cff916ab0a8e1e91` |
| `check_strategy` | `dcedb91280542acf` |
| `check_climb` | `13ab8986ad71cb77` |
| `check_effects` | `82ce807572a4cf71` |
| `check_terrain_effects` | `e98d8714e5bed192` |
| `check_move_types` | `e451754a4e21329a` |

## 4. 確かめ方

1. 戦略エディターの「技を作る…」から「召喚を追加」を押す。
2. 兵種と人数を選び、射程と溜めを変えて下見する。技を人材に割り当てて保存する。
3. 通常戦闘でその人材を出撃させる。現れた部隊を選び、戦場とミニマップを確認する。

![通常戦闘に加わった二人の槍兵](images/summon-wave-battle.png)

## 5. 主な変更

- C++は召喚の準備と配置を行い、呼び出し元を `get_summon_sources()`、準備中の術者と経過時間を `get_summon_casts()` で返す。
- 戦闘シーンは兵と部隊の追加時に情報と描画容量を更新する。戦略の生き残り集計には元の出撃枠を使う。
- 制作画面は内蔵の兵種一覧から選び、シナリオに兵種IDを保存する。
- 開始コミット `29c6bb8`。作業場所 `%TEMP%/vahren-authoring-roundtrip-dec03`。Windowsの組み立ては GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。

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

変更範囲の検査 OK 21 件、NG 0 件。

```text
b4158ed 技エディターで召喚を制作して通常戦闘で使う
```
