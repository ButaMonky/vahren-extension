# 連射中の移動速度を設定する

## まとめ

「技を作る」で飛び道具の連射を有効にすると、「発技中の移動速度（%）」を設定できる。0%では従来通り停止し、50%なら通常の隊形移動の半分、100%なら通常速度で歩く。溜め・連射・硬直の間に地面への移動命令があるときに効く。発射はその刻みの移動前の位置から行い、射程や地面の通行判定は通常戦闘の規則を使う。

下見は移動命令の先を点線で表示し、使用者と弾の位置を同じ刻みから読み戻す。標的の戦闘不能と次の発射が重なる場面では、残弾を止め、すでに出た弾は飛び続ける。下見で唯一の味方を固定すると戦闘が終わり弾まで止まる問題を、下見の戦場に予備の味方を置くことで解消した。

![移動速度50%で歩き射ちする下見](images/projectile-volley-move.png)

## 確認結果

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 移動率、発射時刻・位置、射程外中断、途中保存、下見 | 12 | 0 |
| 移動率の制作画面・再読込・通常戦闘の移動命令 | 10 | 0 |
| 既存の扇状連射の戦闘計算／制作画面 | 13／12 | 0 |
| 既存のランダム散布の戦闘計算／制作画面 | 14／13 | 0 |
| 既存の連射の戦闘計算／制作画面 | 18／67 | 0 |

| 照合 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| check_determinism | 合格 | 0 | cb28a9fe94cc8b20 |
| check_switch | 合格 | 0 | cff916ab0a8e1e91 |
| check_strategy | 合格 | 0 | dcedb91280542acf |
| check_climb | 15 | 0 | 13ab8986ad71cb77 |
| check_effects | 22 | 0 | 82ce807572a4cf71 |
| check_terrain_effects | 16 | 0 | e98d8714e5bed192 |
| check_move_types | 20 | 0 | e451754a4e21329a |

## 決めたことと作業範囲

- 移動命令の速度を変える設定とした。発動だけで使用者を指定距離だけ押し出す設定は別項目。
- 移動率が正の技を含む途中保存は内部版21。状態は既存の位置・移動命令・連射の保存を使う。移動率0の途中保存は従来の形式。地図の形式に差分はない。
- Windows DLLを更新した。Linux用の同梱バイナリは今回未更新。

手で試すには、貫通弾を作り、移動率50%を入力して再生位置を動かす。技を人材に付けて出撃し、溜め中に敵の少し手前の地面を右クリックすると歩きながら発射する。

起点 b311ca0e、作業枝 codex/projectile-volley-move、作業場所 %TEMP%/vahren-authoring-roundtrip-dec03。
Windowsビルドは scons platform=windows target=template_release use_mingw=yes。MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 27d9dd2。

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
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-authoring-roundtrip-dec03\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-authoring-roundtrip-dec03\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-authoring-roundtrip-dec03\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

結果：OK 12 件、NG 0 件
