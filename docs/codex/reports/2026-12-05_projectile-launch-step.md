# 飛び道具の初弾の踏み込み・反動

## まとめ

「技を作る」で飛び道具の連射を有効にすると、「初弾の踏み込み・反動（マス）」を −3〜+3 マスで設定できる。最初に発射できた弾を元の位置から出し、その直後に使用者が一度だけ移動する。正の値で照準へ踏み込み、負の値で反動によって後退する。

踏み込みは近い標的の手前まで。地図の外、通れない段差・穴・壁・閉門に当たる場合も発射は成立し、移動だけ止まる。射程を失って初弾が取り消された場合は移動も起こらない。既存の部隊の歩き射ち・散布と組み合わせられる。

![下見で初弾と1.5マスの反動を確認](images/projectile-launch-step.png)

## 確認結果

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 前進・反動、地形、近接、歩き射ちとの組み合わせ、途中再開 | 18 | 0 |
| 技の制作・下見・再読込・通常戦闘 | 10 | 0 |
| 歩き射ちの戦闘計算／制作画面 | 13／9 | 0 |
| 扇状連射・ランダム散布の戦闘計算 | 13／14 | 0 |
| 槍の踏み込み／通常の連射の戦闘計算 | 28／18 | 0 |

実装前は、初弾の発射だけ起こり使用者は動かず、最初の専用試験で8件が失敗した。作品を開き直し、通常戦闘で初弾と同じ刻みに1.5マス後退することを確認。連射の途中保存から再開しても移動が二重に起きないことを別の試験で確認した。

## 決めたことと作業範囲

- 参照側の「発射時に発射者を動かす」に相当する設定を、一度の発技の初弾で適用した。前進距離は標的の半径を考慮する。経路には既存の地形・閉門判定を使い、ほかの生存ユニットを経路の壁としては扱わない。[参照の技設定](https://w.atwiki.jp/vahren_ency/pages/378.html)
- 移動設定を使う戦闘の途中保存だけ内部版22。地図形式に差分はない。初弾を識別する際は既存の残弾数を用いる。
- Windows DLLを更新した。Linux用の同梱バイナリは今回未更新。

手で試すには、貫通弾の連射を有効にし、初弾の踏み込み・反動を −1.5 にする。「再生位置」を初弾の前後で動かし、使用者が下がっても弾は元の位置から飛ぶことを見る。同じ技を人材に付け、出撃する。

起点 3381004b、作業枝 codex/projectile-launch-step、作業場所 %TEMP%/vahren-authoring-roundtrip-dec03。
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

| 照合 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| check_determinism | 合格 | 0 | cb28a9fe94cc8b20 |
| check_switch | 合格 | 0 | cff916ab0a8e1e91 |
| check_strategy | 合格 | 0 | dcedb91280542acf |
| check_climb | 15 | 0 | 13ab8986ad71cb77 |
| check_effects | 22 | 0 | 82ce807572a4cf71 |
| check_terrain_effects | 16 | 0 | e98d8714e5bed192 |
| check_move_types | 20 | 0 | e451754a4e21329a |
