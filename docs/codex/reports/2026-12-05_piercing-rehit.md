# 貫通弾が同じ相手に再命中する距離

技エディターの貫通弾で「同じ相手に再命中」を有効にすると、同じ相手に前回当たった位置から、弾が指定の距離を進んだ後に再判定する。その位置で弾が相手の体に触れていれば命中する。再命中も命中上限の回数に数える。

一本の弾が一刻みに複数の相手に触れた場合は、発射点からの接触距離が短い順に判定する。接触距離が同じ場合はユニット番号順。先の命中で倒れた相手には、同じ刻みでも続けて当たらない。

![貫通弾の再命中距離と下見の時刻](images/piercing-rehit.png)

## 手で確かめる

1. 技エディターで貫通弾を選び、「同じ相手に再命中」を有効にする。
2. 再命中までの距離0.5マス、命中上限5回にする。下見を進めて、標的に触れている間の命中回数を確かめる。
3. 人材に割り当てて保存し、通常戦闘で試す。体が大きく、弾が長く重なる相手ほど再命中しやすい。

## 変更と判断

- 再命中距離は0.05〜20マス。体との接触の有無を毎回調べる。効果の間隔は秒数から独立しているため、速度が変わると命中する時刻が変わる。
- 有効にした戦闘では内部チェックポイントの版26を使い、弾ごとに命中位置を保存する。作品や地図の形式は従来どおり。
- Windows用戦闘ライブラリを更新。旧版のライブラリでは再命中の下見に対応していない旨を表示する。Linux用同梱ファイルは従来版。
- 起点 `a92e9d16`、作業枝 `codex/piercing-repeat-hit`、作業場所 `%TEMP%/vahren-vt-author-audit-dec05`。Windows・Godot 4.7.2。

## 確認結果

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| ネイティブの検証、同じ刻みの順序、速度差、命中上限、途中再開 | 12 | 0 |
| 1920×1080の制作画面、下見、保存、別フォルダーに開き直して通常戦闘 | 18 | 0 |
| 旧DLLで非対応の表示と既存の貫通弾 | 5 | 0 |
| 既存の貫通弾、同時命中、連射、旋回、落下、再開の関連試験 | 103 | 0 |

- 速度0.1・飛距離120の下見を終点付近まで動かした計測は、射程6で336 msから19.9 ms。射程20での変更後は45.2 ms。通常条件の121サンプルは合計3.34 ms。Windowsのヘッドレス計測。
- 下見は、静止した標的の当たり判定を弾が通過するまで実際の戦闘処理を使う。通過後は進んだ距離だけを計算する。
- 実装前の新しい試験は成功0、失敗3。試験の配置に非交戦の通常敵を加え、戦闘が開始直後に終わらず弾の命中を計測できるようにした。

| 照合 | 値 |
| --- | --- |
| check_strategy | 1b723762c6ff281a |
| check_determinism | cb28a9fe94cc8b20 |
| check_switch | cff916ab0a8e1e91 |
| check_climb | 13ab8986ad71cb77 |
| check_effects | 82ce807572a4cf71 |
| check_terrain_effects | e98d8714e5bed192 |
| check_move_types | e451754a4e21329a |

C++ のビルドは GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 (`27d9dd2`) で実施。

```text
scons platform=windows target=template_release use_mingw=yes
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

## 変更ファイル

- `native/core/battle_core.cpp`・`.h` と `battle_checkpoint.cpp` に再命中の判定、弾ごとの命中履歴、途中保存を追加。
- `native/godot/battle_native.cpp`・`.h`、`scripts/combat_skill.gd`、`scripts/battle_sim.gd` に入力検査と戦闘への引き渡しを追加。 `supports_piercing_rehit()` は使うライブラリが再命中に対応しているかを返す。
- `scripts/strategy/combat_skill_editor.gd` に距離設定、命中上限の単位切り替え、下見を追加。
- `tests/check_piercing_rehit.gd`・`tests/editor_piercing_rehit.gd` に試験を追加。Windows DLL、報告書と画面写真を更新。

範囲検査は OK 13、NG 0。
