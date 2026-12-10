# ギミックで戦闘の残り時間を変更する

## 1. まとめ

ギミックの「戦闘の残り時間を変更」から変更時刻と正負の秒数を指定できる。設定したコマで延長・短縮し、残りが尽きた場合は既存の時間切れ処理へ進む。元の設定の制限時間に達したコマの延長も有効。同じコマに複数あれば台本の並び順で処理し、保存の再開後は済んだものを再実行しない。

![真上と斜めの表示で、1秒の位置に2秒の延長を設定](images/2026-12-05-gimmick-battle-deadline.png)

## 2. 実装と確認

| 項目 | 確認 |
| --- | --- |
| 編集・保存 | ギミックの追加メニューから時間変更を選択。右の設定で時刻・秒数を入力し、タイムラインの◆でも時刻を移動できる。1920×1080の真上・斜め2画面で保存し、地図から台本を読み直して戦闘計算へ渡した。 |
| 通常の時間切れ | 元の期限と同じ刻みでも延長が先に効く。短縮で残りが尽きればその刻みで時間切れ。敵の全滅が同じ刻みに起きれば既存の通常勝利が先。 |
| 再開 | 延長前の保存から再開し、予定コマで延長。延長後の保存は変更後の期限を復元し、その後の短縮を一度だけ実行する。 |
| 互換 | 変更した期限を含むネイティブ保存だけ版13。元の初期ルールは維持され、期限変更を使っていない保存は従来の版で書く。新機能は今回組み立てたWindows DLLで確認した。Linuxのバイナリは更新していない。 |

変更範囲はギミックのトラック定義・時間軸・実行、戦闘ラッパーとおまかせ戦闘、ネイティブの期限と保存、Windows DLL、既存のギミック試験、報告書と写真。ネイティブの `change_deadline(seconds)` が秒数を加減し、`get_deadline_ticks()` が現在の絶対期限を返す。台本の設定値は±3,600秒、期限は原則開始から3,600秒以内。元のルールがそれより長い場合は元の期限を上限にする。

## 3. 変更前後の確認

追加したヘッドレス試験は変更前に19成功・7失敗。うち失敗7件は、新しい時間変更の編集・実行・再開によるもの。

手元で試すには、ギミックで台本を作り「戦闘の残り時間を変更」を追加する。時刻と残り時間の増減を設定し、地図を保存して開き直してから、試験戦闘で変更時刻の直前・直後の表示を見比べる。

## 4. 組み立て・作業起点

MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。作業場所 `%TEMP%/vahren-vt-coverage-followup`、起点 `26d1ab77`、枝 `codex/gimmick-battle-deadline`。

```text
scons platform=windows target=template_release use_mingw=yes
```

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
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

## 5. 最終結果

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 戦闘台本の部隊移動と期限変更（1920×1080・2画面） | 33 | 0 | |
| 同上（画面なし） | 26 | 0 | |
| 戦闘の時間切れ | 45 | 0 | |
| 戦闘途中の増援 | 16 | 0 | |
| 設置技からの派生 | 101 | 0 | |
| check_determinism | 合格 | 0 | cb28a9fe94cc8b20 |
| check_switch | 合格 | 0 | cff916ab0a8e1e91 |
| check_strategy | 合格 | 0 | dcedb91280542acf |
| check_climb | 15 | 0 | 13ab8986ad71cb77 |
| check_effects | 22 | 0 | 82ce807572a4cf71 |
| check_terrain_effects | 16 | 0 | e98d8714e5bed192 |
| check_move_types | 20 | 0 | e451754a4e21329a |

照合値7本一致。範囲検査 OK 14、NG 0。次の作者向け経路は[指定した人材・区域を狙う発技 #915](https://github.com/ButaMonky/vahren-extension/issues/915)。
