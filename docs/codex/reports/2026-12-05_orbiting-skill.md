# 術者の周りを回る技を作る

技エディターの「周回する技を追加」で、周回半径、一周の秒数、判定半径、持続時間と判定間隔を決められる。効果の中心は使用者の位置から地図の右方向へ出て、周囲を回る。使用者が動くと周回の中心も移動する。

下見で、円の位置と判定の刻みを確認できる。通常戦闘でも表示中の円を基準に、指定した間隔で敵に命中する。術者が倒れると周回を終了し、地図外を通る間は表示と判定を休む。

![使用者を中心に周回する範囲と判定間隔の下見](images/orbiting-skill.png)

## 手で確かめる

1. 「技を作る」で「周回する技を追加」。周回半径4マス、一周0.8秒、判定半径1.25マス、判定間隔0.2秒にする。
2. 再生位置を0秒、0.2秒、0.4秒、0.2秒へ動かし、円の位置と判定が同じ刻みに戻るか確認する。
3. 人材に割り当てて保存する。戦闘で技を発動させて術者を移動し、発動中の中心が移ることを確認する。

## 変更と判断

- データは既存の持続技に `orbit_radius`・`orbit_period` を追加。射程は技を使い始められる距離。周回半径は術者から動く円の中心まで、判定半径はその円で判定する広さ。
- 既存の固定設置技の派生先指定には通常の設置技を使う。今回追加した周回の半径は一定。
- 周回技を持つ戦闘だけ内部チェックポイントの版25を使う。Windows用ライブラリを更新。旧版のライブラリでは下見に対応していない旨を表示する。Linux用同梱ファイルは従来版。
- 起点 `a16eb99d`、作業枝 `codex/orbiting-skill`、作業場所 `%TEMP%/vahren-vt-author-audit-dec05`。Windows・Godot 4.7.2。

## 試験と実測

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 周回位置と判定、術者の移動・戦闘不能、地図外、保存と再開 | 15 | 0 |
| 1920×1080での下見、人材への割り当て、作品の持ち出し、通常戦闘 | 17 | 0 |
| 旧ライブラリでの対応表示 | 4 | 0 |
| 既存の固定設置技、派生、放物線、落下弾、戦場切り替え後の復元 | 152 | 0 |

照合値7本が一致。戦闘 `cb28a9fe94cc8b20`、戦場切り替え `cff916ab0a8e1e91`、戦略 `1b723762c6ff281a`、登れる段差 `13ab8986ad71cb77`、効果 `82ce807572a4cf71`、地形効果 `e98d8714e5bed192`、動き方 `e451754a4e21329a`。

下見を画面なしで計測した。設定を変更して計算し直す時間の中央値は、持続1秒で1.57 ms、5秒で2.14 ms、20秒で3.91 ms。20秒の下見を逆方向に120回読み出す処理は合計0.48 ms。画面を描く時間は含まない。

実装前は周回指定、入力の検査、戦闘ライブラリへの対応が失敗。最初の戦闘試験で技が始まらなかった原因は、試験用の術者にも戦闘開始時の待ち時間があったため。計算試験は初回だけの発動を指定し、通常戦闘の試験は発動可能になるまで通常の命令を繰り返して、発動刻みを基準に測った。

## 組み立て

`scons platform=windows target=template_release use_mingw=yes`。MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_checkpoint.cpp ...
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-vt-author-audit-dec05\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-vt-author-audit-dec05\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-vt-author-audit-dec05\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

範囲検査は OK 13、NG 0。
