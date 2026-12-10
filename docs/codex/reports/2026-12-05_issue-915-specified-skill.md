# 戦闘の台本で作品の技を指定する

## 1. まとめ

「人材の技を使う」と「区域を狙って技を使う」に作品の技IDを追加した。空欄で装備中の技を使用し、作品の技IDを入力するとそのトラックだけ別の技を使う。術者の兵種・通常装備は維持する。指定した技は溜め、弾、命中Lua、派生、戦闘ログ、技の粒子の参照先に引き継がれる。

![真上と斜めの2画面で区域と作品の技IDを設定](images/2026-12-05_issue-915-specified-skill.png)

## 2. 実装と確認

| 項目 | 結果 |
| --- | --- |
| 作者画面 | 1920×1080の真上・斜めで技IDを指定し、地図を保存して再読込。装備技の発動Luaが偽でも、別に選んだ設置技を区域中央へ出せた。存在しない技IDでは発技しない。 |
| 出場と命中 | 名前付き予備隊から指定人材へ別の追尾弾を撃ち、本人の兵種と通常装備が変わらず、選んだ技の発動条件・命中Lua・命中ログの名前とIDが働くことを確認。 |
| 派生 | 命中から出た設置技も親の技情報を保持する。設置後の保存を開き、元の設置と照合値が一致した。 |
| 保存 | 溜めと飛翔から再開し、同じ相手に命中した。指定技を含む戦闘状態だけネイティブ保存を版15にする。旧Windows DLLで保存した版14の区域連射を新DLLで開き、刻み・HP・照合値が一致した。 |
| 表示 | 発射口・粒子・回復・召喚の表示に実際の技の型を渡す経路を追加。戦闘ログは既存の画面経路も再試験した。 |

術者に合わせた技の計算データを戦闘開始時に登録する。相手への予約は `queue_person_skill(caster, target, profile)`、区域は `queue_person_skill_at(caster, point, profile)`。通常装備は profile の省略または -1。命中や描画通知は従来の配列の列数を保ち、行順が同じ技番号の配列で補う。派生の順番は術者と技の組ごとに管理する。

Windowsで確認。Linuxのライブラリ、部隊全員への発令、戦闘不能位置からの発技は今回の確認範囲外。[Issue #915](https://github.com/ButaMonky/vahren-extension/issues/915)

## 3. 手で確認する

作品の「技を作る」に技を登録する。地図のギミックで「人材の技を使う」か「区域を狙って技を使う」を追加する。時刻・術者・照準を設定し、「作品の技ID」に登録時のIDを入れる。地図を保存して開き直し、人材を含む編成で戦闘を開始する。

## 4. 組み立て・変更範囲

C++の戦闘・保存・つなぎ役とWindows DLL、ギミックの定義・実行、戦闘のLuaと表示・ログ、該当試験、報告書と写真。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。作業場所 `%TEMP%/vahren-vt-coverage-followup`、起点 `e73d440f`、枝 `codex/gimmick-specified-skill`。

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

## 5. 試験結果

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| ギミックの部隊命令（1920×1080・2画面） | 78 | 0 | |
| 同上（画面なし・命中ログの追加確認を含む） | 65 | 0 | |
| 戦闘ログの既存試験 | 20 | 0 | |
| 技の発動条件Lua | 22 | 0 | |
| 技の命中Lua | 50 | 0 | |
| 設置技からの派生 | 101 | 0 | |
| 弾の連射 | 18 | 0 | |
| 戦闘途中の増援 | 16 | 0 | |
| 旧DLLで保存した版14の区域連射 | 1 | 0 | 5121479b3b505634 |
| check_determinism | 合格 | 0 | cb28a9fe94cc8b20 |
| check_switch | 合格 | 0 | cff916ab0a8e1e91 |
| check_strategy | 合格 | 0 | dcedb91280542acf |
| check_climb | 15 | 0 | 13ab8986ad71cb77 |
| check_effects | 22 | 0 | 82ce807572a4cf71 |
| check_terrain_effects | 16 | 0 | e98d8714e5bed192 |
| check_move_types | 20 | 0 | e451754a4e21329a |

変更前は指定技を識別するネイティブAPIがなく、追加試験が失敗した。変更後は照合値7本一致、範囲検査 OK 15、NG 0。
