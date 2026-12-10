# #1023 嵐の谷の見本の戦闘途中保存を復元する

起点 `45b10335`、枝 `codex/valley-large-stage-checkpoint`。32部隊編成で59刻みの保存内容を確認すると、敵部隊17の攻撃対象0が倒れて指示なしになり、経路は空だが通過点番号1が残っていた。空の戦闘計算への直接復元でも C++ の経路検証で拒否された。4部隊では同時刻に発生しない。

攻撃の取りやめ時は通過点番号も0に戻す。旧データを読む時は指示なし・空の経路・正の通過点番号が揃う場合だけ番号を0にし、その後は従来の検証を通す。旧DLLで保存した実データを新DLLで読み、同じ照合値になることを確認した。保存形式に変更なし。Linuxの同梱ライブラリの更新は #475。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 嵐の谷の全32部隊・4部隊の復元、修正前 | 10 | 1 |
| 同じ手順、修正後 | 14 | 0 |
| 手前やられ・全32部隊・途中復元、1920×1080 | 70 | 0 |
| 戦闘途中復元／耐久物／人材の戦闘不能 | 26／16／12 | 0 |

| 照合 | 値 |
| --- | --- |
| check_determinism | cb28a9fe94cc8b20 |
| check_switch | cff916ab0a8e1e91 |
| check_strategy | 1b723762c6ff281a |
| check_climb | 13ab8986ad71cb77 |
| check_effects | 82ce807572a4cf71 |
| check_terrain_effects | e98d8714e5bed192 |
| check_move_types | e451754a4e21329a |

初回の照合確認スクリプトでは、過去の個別報告書にあった戦略の値を参照したため不一致を表示した。起点のDLLを別作業ツリーで実行して `1b723762c6ff281a` を確認した。リポジトリの `tools/run_tests.ps1` の既定と今回の7本が一致する。

範囲検査 OK 6、NG 0。組み立ては `scons platform=windows target=template_release use_mingw=yes`。MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。出力の末尾：

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_checkpoint.cpp ...
Compiling shared core\battle_core.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-vt-author-audit-dec05\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-vt-author-audit-dec05\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-vt-author-audit-dec05\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```
