# 技エディターで範囲技を作る

## 1. まとめ

「技を作る…」に「範囲技を追加」を加えた。射程・円の半径・溜め時間を決め、再生位置を動かして発動するコマを下見できる。人材に割り当てて保存すると、通常戦闘で使える。

| 確認した動き | 結果 |
| --- | --- |
| 溜めと発動 | 最初に狙った場所へ予告円を出し、溜めが終わった刻みに体が円へ触れている敵に一度だけ命中する |
| 地図と途中の変化 | 範囲から出た敵と味方は無傷。発動者が倒れたり地図が切り替わったりすると解除する。狙われた敵が倒れても予告した場所で判定する |
| 木などの景観物 | 敵兵が範囲を出ても、円の中に残った木は傷つく。破壊と切り株の表示を従来の処理で進める |
| 数値と画面 | 30刻み/秒の戦闘で、8.10秒・8.30秒がそれぞれ243・249刻みになる。下見も同じ時刻。地形の変化で予告円を描き直す |

## 2. 決めたこと

- 発動時は既存の防御・高低差・攻撃のルールを使用し、同じ刻みの複数命中は発動者と対象の番号順で処理する。
- 景観物は、台本の円と同じように足元の点を調べる。部隊の乱数は使わず、術者の攻撃力に補正を掛けた値を渡す。同じ種で木あり・なしの部隊の結果を比較した。
- Linux用の戦闘ライブラリは更新していない。対応する戦闘機能がない環境では制作画面で案内が出る。

## 3. 試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `check_area_burst` | 20 | 0 |
| `check_area_skill_editor`（画面なし・ありで各1回） | 各18 | 0 |
| `check_area_scenery` | 9 | 0 |
| 既存の景観物・槍突き・追尾弾 | 71 | 0 |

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

1. 戦略エディターの「技を作る…」から「範囲技を追加」を押す。
2. 射程・半径・溜め時間を設定し、横棒で溜めから発動へ進める。人材に割り当て、保存して開き直す。
3. 通常戦闘でその人材を出撃させ、円が出る間は無傷で、発動したときだけ円に触れる敵に当たることを確認する。

![射程・半径・溜め時間を調整する画面](images/area-burst-editor.png)

![水路と時計塔の街で表示される範囲技の予告円](images/area-burst-battle.png)

## 5. 主な変更

- 戦闘のC++は発動待ちの円を `get_area_bursts()`、発動した範囲と景観物への威力を `get_area_impacts()` で返す。描画は前者を使い、戦闘の景観物処理は後者を受け取る。
- 技の保存と人材への割り当ては既存の技エディターと出撃処理を使う。範囲技の試験を3本追加した。
- 開始コミット `a43cb21`。作業場所 `%TEMP%/vahren-authoring-roundtrip-dec03`。Windowsの組み立ては GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。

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

変更範囲の検査 OK 17 件、NG 0 件。

```text
c9af42a 範囲技を作り部隊と景観物に当たるようにする
```
