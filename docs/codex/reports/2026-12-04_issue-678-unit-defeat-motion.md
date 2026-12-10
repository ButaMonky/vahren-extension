# #678 倒れる動きを制作して通常戦闘で再生

「ボーン・動き」の「倒れる」に骨のキーを作成し、動きに名前を付けて保存する。「兵種と配属」からも下見できる。通常戦闘で死亡したユニットは、その場で動きを一度再生する。建物やほかの兵種と同じバッチで奥行き順に描き、体力バーや足元の影は死亡時に消す。戦闘が決着した後も演出は最後まで再生する。

![「倒れる」の途中の姿勢](images/unit-defeat-motion-authoring.png)

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 倒れる動きの制作・保存・実戦描画（Windows Radeon OpenGL 1920×1080） | 9 | 0 |
| 既存の被弾モーション | 7 | 0 |
| 既存の待機・歩行・槍突きの戦闘 | 12 | 0 |

試験では敵の最後の1人を倒す通常戦闘を使った。勝敗決定後の同じ戦闘刻みで姿勢が描画バッファに反映されること、再生中の同じ時刻で体力バーを増やさないこと、再生終了時に描画する部品数が減ることを確認した。最初の描画試験では体力バーと時限エフェクトが同じバッファに入るため比較する時刻をそろえた。

## 照合値

| 試験 | 照合値 |
|---|---|
| 同じ種の戦闘 | cb28a9fe94cc8b20 |
| 地図切替 | cff916ab0a8e1e91 |
| 戦略 | dcedb91280542acf |
| 登攀 | 13ab8986ad71cb77 |
| 効果 | 82ce807572a4cf71 |
| 地形と効果 | e98d8714e5bed192 |
| 移動種別 | e451754a4e21329a |

最初に PowerShell の子プロセスから起動した一時コピーに `library/共通` がなく、戦略試験で `wall_stone` の定義不足が出た。日本語パスをコピーできる基準ブランチと同じ起動方法で、完成DLLの戦略試験を再実行した。

## 組み立て

MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。コマンドは `scons platform=windows target=template_release use_mingw=yes`。Linux 用ライブラリへの反映は未実施。戦闘の計算とデータ形式に差分なし。

Windows DLL SHA-256: d78fda9d038ac01d6e370ef9800878ed9a488c68095da447b529064e64eac426

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared godot\sprite_batch.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-dec04-remove-status\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-dec04-remove-status\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-dec04-remove-status\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-678-unit-defeat-motion.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/unit-defeat-motion-authoring.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/godot/sprite_batch.cpp（許可：prototypes/09_strategy/native/godot/sprite_batch.cpp）
OK  prototypes/09_strategy/scripts/editor/motion_maker.gd（許可：prototypes/09_strategy/scripts/editor/motion_maker.gd）
OK  prototypes/09_strategy/scripts/rig_battle_view.gd（許可：prototypes/09_strategy/scripts/rig_battle_view.gd）
OK  prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd（許可：prototypes/09_strategy/scripts/strategy/unit_roster_editor.gd）
OK  prototypes/09_strategy/tests/editor_motion_defeat.gd（許可：prototypes/09_strategy/tests/editor_motion_defeat.gd）
結果：OK 8 件、NG 0 件
```
