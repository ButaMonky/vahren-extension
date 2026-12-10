# 貫通弾と跳弾の扇状連射

## まとめ

「技を作る」で貫通弾・跳ね返る弾の連射をオンにし、「扇の全角度（度）」を設定できる。60度で3発なら照準を中心に−30・0・+30度。2発以上は両端の間を等間隔に分ける。設定範囲は0〜140度。0度・未設定・1発では正面へ発射する。

下見の点線は発射角、動く点は通常戦闘と同じ計算による弾の位置を表す。命中表示をオンにしている場合、標的に当たった刻みに輪が出る。発射前に標的を失えば残弾を止め、先に出た弾の向きは維持する。通常戦闘では扇の途中で保存し、再開後の残弾と命中が連続プレイに一致する。

![60度に広がる三連射の下見](images/projectile-volley-fan.png)

## 確認結果

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 新規の扇状連射。発射角、左右と中央の実命中、射線外の敵、中断、途中再開、旧保存形式 | 13 | 0 |
| 技エディターの角度入力、下見、作品の再読込、通常戦闘 | 13 | 0 |
| 既存連射の戦闘計算 | 18 | 0 |
| 既存連射の制作画面と通常戦闘 | 67 | 0 |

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

- 旧作の発射角の設定を参照し、技作者が操作しやすいよう照準を中心とする全幅を入力する形にした。ランダム散布、発技時の移動・減速は今回の対象外。[参照の技設定](https://w.atwiki.jp/vahren_ency/pages/378.html)
- 角度を持つ戦闘の途中保存だけ、内部チェックポイントに版19で角度を書き出す。古い版を読め、角度0と未設定は旧形式の同じバイト列。地図の形式に差分はない。
- 変更は戦闘の発射・途中保存、技の検査・入力・下見、専用試験2本、Windows DLL、報告と画像。Windows側で確認し、Linuxの同梱DLL相当品は既存手順の対象。

手で試すには、貫通弾を作り、連射3発・間隔0.35秒・扇60度を設定する。再生位置を3発目以後まで進め、点線に沿う弾を確認する。技を保存し、人材に割り当てて出撃する。

起点 ea9fe209、作業枝 codex/projectile-volley-fan、作業場所 %TEMP%/vahren-authoring-roundtrip-dec03。
Windows向けビルドは scons platform=windows target=template_release use_mingw=yes。MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 27d9dd2。

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared godot\battle_native.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-authoring-roundtrip-dec03\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-authoring-roundtrip-dec03\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-authoring-roundtrip-dec03\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

結果：OK 12 件、NG 0 件
