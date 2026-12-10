# 着弾点の真上から落ちる弾

技エディターで「落下弾を追加」を押すと、射程、落下開始の高さ、着弾までの時間、範囲の半径を設定できる。発動時に着弾地点を固定し、発射時の地面の高さに開始高さを足した位置から、真下に落ちる。下見と通常戦闘は同じ計算から弾の位置を読む。

飛行中に弾が通る範囲にはダメージを与えない。着弾時に地面があれば、円に触れる敵に一度だけ判定を適用する。再生位置を戻すと以前のコマに戻り、通常戦闘の途中保存を再開しても同じ刻みで着弾する。参照作品の調査では放物線・落下・周回を別の技として整理しており、今回は落下を追加した。[参照作品との比較](2026-12-05_vt-battle-and-script-capabilities.md)

![落下弾の高さと着弾点の下見](images/projectile-drop.png)

## 手で確かめる

1. 「技を作る」で「落下弾を追加」。射程6マス、開始高さ24段、着弾まで0.4秒、半径1.75マスに設定する。
2. 下見を0.2秒、0.4秒、0.2秒の順に動かす。横位置が固定され、着弾の刻みでだけ判定を表示する。
3. 人材に技を付け、作品を保存して開き直す。通常戦闘で発動させて着弾地点と命中の時刻を確かめる。

## 変更と判断

- 既存の範囲技の飛行と着弾を再利用した。作者の技では `arc_drop: true` で落下を選ぶ。高さは1〜64段で、範囲技の繰り返しと併用しない。
- 落下を含む戦闘でだけ、内部チェックポイントの版24を使う。従来の放物線は版23。作品や地図の形式は従来どおり。
- Windows用ライブラリを更新。古いライブラリでは落下弾の下見と試遊に非対応と表示する。Linux用の同梱ファイルは従来版。
- 起点 `89f4c716`、作業枝 `codex/projectile-vertical-drop`、作業場所 `%TEMP%/vahren-vt-author-audit-dec05`。Windows・Godot 4.7.2。

## 確認結果

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 落下の高さ・同時刻の判定・穴・途中保存 | 12 | 0 |
| 1920×1080で制作、割り当て、持ち出し、出撃設定、戦闘と再開 | 22 | 0 |
| 旧ライブラリでの制作画面と対応表示 | 4 | 0 |
| 既存の放物線の計算と画面、一斉射・連射、範囲技、戦場切り替え後の復元 | 97 | 0 |

照合値7本が一致。戦闘 `cb28a9fe94cc8b20`、戦場切り替え `cff916ab0a8e1e91`、戦略 `1b723762c6ff281a`、登れる段差 `13ab8986ad71cb77`、効果 `82ce807572a4cf71`、地形効果 `e98d8714e5bed192`、動き方 `e451754a4e21329a`。

修正前の新試験では、落下指定の保存、無効な入力の検査、ネイティブの対応が失敗した。画面の試験中、前の防衛戦の修正で試験戦闘の出撃設定にも攻め側の番号を要求するようになっていたことを確認した。配置だけを渡す試験戦闘でも開けるように戻し、既存の放物線の画面試験で再確認した。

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

範囲検査は OK 14、NG 0。
