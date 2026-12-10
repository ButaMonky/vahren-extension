# 放物線の弾を制作し、通常戦闘で着弾させる

## まとめ

技エディターの「放物線の弾を追加」で、射程、弧の高さ、着弾までの飛行時間、範囲の半径を設定する。横からの下見に、飛行済みの区間、現在の弾、これから飛ぶ区間を表示する。縦の目盛りは同じ高さ単位で比較でき、再生位置を戻しても同じ場所を表示する。通常戦闘の斜め表示にも同じ計算の弾が出る。

発射時に着弾点を固定する。飛行中は敵、壁、段差と接触しない。地面がある地点への着弾時に、敵の体が円に触れていれば既存の範囲技と同じ判定を適用する。味方と、着弾前に円から離れた敵は無傷。穴への着弾では範囲判定を行わない。

専用の着弾は1回。保存中の弾と兵種を結び付けるため、この技を含む戦闘の内部チェックポイントを版23にする。既存作品の形式と地図の形式は従来どおり。Windows用DLLを更新した。Linux用の同梱ライブラリは未更新で、古いライブラリでは下見できない旨を表示する。

![飛行中の弾と着弾点の下見](images/projectile-arc.png)

## 手で確かめる

1. 「技を作る」から「放物線の弾を追加」を押す。
2. 射程6、弧の高さ18段、飛行時間0.4秒、半径1.75マスにする。
3. 再生位置を0.2秒、0.4秒、0.2秒の順に動かし、弾の頂点、着弾、頂点への復帰を確認する。
4. 人材に技を設定して保存する。別の場所に書き出して開き、戦闘で地上の着弾点に命中が出ることを確認する。

## 確認結果

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 発射、壁の通過、敵の出入り、穴、飛行中の復元 | 9 | 0 |
| 1920×1080の制作画面、シーク、作品の移動、通常戦闘、途中保存と復元 | 19 | 0 |
| 既存の範囲技の計算・エディター | 38 | 0 |
| 既存の一斉射 | 13 | 0 |
| 既存の戦闘途中の復元 | 26 | 0 |

実装前の専用試験は2件とも失敗した。再試験では初回発射時刻を固定する試験の条件、地点を狙った際のLua引数、描画位置の型を修正した。GUIでは着弾の次の刻みを指定し、試験用の戦場で保存を準備してから復元を確認した。

既存の照合値7本は `cb28a9fe94cc8b20`、`cff916ab0a8e1e91`、`dcedb91280542acf`、`13ab8986ad71cb77`、`82ce807572a4cf71`、`e98d8714e5bed192`、`e451754a4e21329a` が一致。

起点 c87198d6、作業枝 codex/projectile-arc-impact、作業場所 %TEMP%/vahren-vt-author-audit-dec05。Godot 4.7.2。
`scons platform=windows target=template_release use_mingw=yes`。MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 27d9dd2。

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
