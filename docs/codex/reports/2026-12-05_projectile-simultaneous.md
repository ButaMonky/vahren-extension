# 飛び道具を同じ刻みに一斉発射する

## まとめ

技エディターで連射を有効にし、発射数を2発以上、発射の間隔を0秒にすると、溜めが終わった刻みに全弾が出る。タイムラインでは重なる印を1つにまとめ、発数を表示する。発射点から弾が出る順番、散布角度、硬直、通常攻撃間隔は、既存の連射の処理を使う。

一斉射と踏み込み・反動を併用すると、全弾を同じ位置から撃ってから一度だけ移動する。正の間隔を使う連射では、従来どおり初弾の後に移動する。既存の発射間隔を保持し、作品と途中保存の形式は変更していない。発射数の上限は8発。正の間隔は0.01秒単位で入力でき、発射時刻を戦闘の刻みへ切り上げる。

参照DATで一斉発射の指定が使われていた。今回は追尾弾、貫通弾、跳弾、連鎖弾の一斉射を追加した。[比較報告](2026-12-05_vt-battle-and-script-capabilities.md)

## 手で確かめる

1. 「技を作る」で貫通弾を追加し、連射を有効にする。
2. 溜め0.2秒、4発、発射の間隔0秒、広がり60度を設定する。
3. 下見を0.2秒の前後に動かす。発射前は0発、発射時は4発で、続くコマで扇状に飛ぶ。
4. 作品を保存して開き直し、人材に技を割り当てて戦闘へ出る。

ビルド前の専用試験では、この機能を確認する9件が失敗し、負の間隔の拒否1件が成功した。

![一斉射の4発とタイムラインの発射印](images/projectile-simultaneous.png)

## 確認結果

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 4弾種、時刻、取消、反動、途中保存、下見 | 13 | 0 |
| 1920×1080の制作画面・開き直し・通常戦闘 | 11 | 0 |
| 既存の連射・初弾の反動・扇状連射・ランダム散布・歩き射ち | 76 | 0 |
| 既存の章の人材レベル | 12 | 0 |

最初の再試験で、新しい試験側の辞書による値の上書き、入力確定の待ち、試験用の攻撃間隔を修正した。既存の試験は変更していない。Windows・Godot 4.7.2で専用試験を再実行し、4弾種の一斉射と通常戦闘での制作経路を確認した。

照合値7本は `cb28a9fe94cc8b20`、`cff916ab0a8e1e91`、`dcedb91280542acf`、`13ab8986ad71cb77`、`82ce807572a4cf71`、`e98d8714e5bed192`、`e451754a4e21329a` が一致。

## ビルドと差分

起点 b157e2a5、作業枝 codex/projectile-simultaneous、作業場所 %TEMP%/vahren-vt-author-audit-dec05。Windows DLLを更新した。Linux用の同梱DLL相当の共有ライブラリは未更新。

`scons platform=windows target=template_release use_mingw=yes`。MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 27d9dd2。最終ビルド出力は以下のとおり。

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared godot\battle_native.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-vt-author-audit-dec05\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-vt-author-audit-dec05\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-vt-author-audit-dec05\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```
範囲検査は OK 9、NG 0。
