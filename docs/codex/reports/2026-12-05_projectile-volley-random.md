# 貫通弾と跳弾のランダム散布

## まとめ

「技を作る」で貫通弾・跳ね返る弾の連射をオンにし、「発射方向」で「ランダム散布」を選べる。広がりの全角度を60度にすると、照準の左30度から右30度までの範囲で各弾の角度を抽選する。1発でも使える。0度では正面に進み、散布のための乱数を使わない。初期選択の「等間隔の扇」は前回と同じ。

下見は点線の両端で範囲を示し、実戦と同じ弾道計算で一例を表示する。下見の再生位置を戻しても同じ一例を見られる。通常戦闘では戦闘の乱数を使い、先に出た弾がある状態から保存・再開しても、同じセーブを続けた場合と弾道・命中が一致する。

![ランダム散布と発射範囲の下見](images/projectile-volley-random.png)

## 確認結果

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| ランダム散布の戦闘計算・下見・保存互換 | 14 | 0 |
| ランダム散布の制作画面と通常戦闘 | 14 | 0 |
| 既存扇状連射の戦闘計算・下見・途中保存 | 13 | 0 |
| 既存扇状連射の制作画面と通常戦闘 | 12 | 0 |
| 既存連射の戦闘計算 | 18 | 0 |

実装前は散布技を使っても等間隔になり、専用試験7件が失敗した。実装後、60度の5発を使った戦闘例は −24.06・−18.08・29.80・−26.31・12.26度。試験はこの値への固定ではなく、全弾が範囲内、等間隔にならない、同じ状態から再開すると一致することを確かめる。

## 決めたことと作業範囲

- ランダム散布と等間隔の扇を別の発射方式とした。参照側は扇状と範囲内の方向抽選をそれぞれ設定できる。[参照の技設定](https://w.atwiki.jp/vahren_ency/pages/378.html)
- 有効な散布角を含む戦闘の途中保存だけ内部版20を使う。未設定・0度は旧形式で発射後の乱数状態も一致し、等間隔の扇は版19で保存・再開できる。地図の形式に差分はない。
- Windows DLLを更新。Linux用の同梱バイナリは今回組み立てていない。発技中の減速・移動は別項目。

手で試すには、貫通弾を作り、連射3発・間隔0.35秒・広がり80度・ランダム散布を選び、下見の再生位置を動かす。技を人材に割り当て後、通常戦闘で発射する。

起点 3a331ba7、作業枝 codex/projectile-volley-random、作業場所 %TEMP%/vahren-authoring-roundtrip-dec03。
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

| 照合 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| check_determinism | 合格 | 0 | cb28a9fe94cc8b20 |
| check_switch | 合格 | 0 | cff916ab0a8e1e91 |
| check_strategy | 合格 | 0 | dcedb91280542acf |
| check_climb | 15 | 0 | 13ab8986ad71cb77 |
| check_effects | 22 | 0 | 82ce807572a4cf71 |
| check_terrain_effects | 16 | 0 | e98d8714e5bed192 |
| check_move_types | 20 | 0 | e451754a4e21329a |

結果：OK 12 件、NG 0 件
