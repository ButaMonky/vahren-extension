# 戦闘の台本で、指名した人材へ割り当て済みの技を使う

## 1. まとめ

ギミックの「人材の技を使う」から、時刻・技を使う人材ID・狙う人材IDを入力できる。同じ時刻に予備隊を登場させる場合は、上のトラックに登場、下に発技を置く。先に着任した本人が、指定された相手へ割り当て済みの技を使う。発動の判定は射程・再使用待ち・発動Luaを通る。

![真上と斜めの2画面で発技の時刻・術者・対象を設定](images/2026-12-05_issue-915-person-skill.png)

## 2. 実装と確認

| 項目 | 結果 |
| --- | --- |
| 作者画面 | 1920×1080の真上・斜めでトラックを追加し、時刻・術者・相手を入力。地図を保存して開き直し、保存したトラックを戦闘計算へ渡した。 |
| 指定と発動 | 名前付き予備隊が現れた刻みに発技を開始し、より近い囮に向けず、指定した敵へ一度命中した。Luaが偽、再使用待ち、射程外の場合は命令で発技しない。 |
| 途中保存 | 着任直前、溜め、飛翔の各時点を再開した。飛翔から再開しても指定した相手に命中Luaが適用され、二重発射がない。 |
| 実行順 | 同じ刻みの同じ術者には、先に受け付けた命令を使う。通常攻撃と既存の技の開始処理を共用し、保存形式は従来のまま。 |

変更範囲はギミックのトラック定義と実行、戦闘の人材照合と発技、C++のつなぎ、Windows DLL、ギミック試験、報告書と画面写真。戦闘内の `queue_person_skill(caster, target)` はユニット番号を受けて次の刻みに一度だけ試みる。

Windowsで確認した。Linuxバイナリは従来のもの。区域中央を狙う技、現在割り当てているものと別の技、部隊の全員への発令は [#915](https://github.com/ButaMonky/vahren-extension/issues/915) の残り。

## 3. 手で確認する

ギミックに「予備隊を登場させる」と「人材の技を使う」をこの順に置く。両方を同じ時刻にし、後者に予備隊の人材と狙う人材のIDを入れる。予備隊に使わせたい技を割り当て、試験戦闘の編成に両人材を含めて開く。

## 4. 組み立て・起点

MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。作業場所 `%TEMP%/vahren-vt-coverage-followup`、起点 `3a3ab61c`、枝 `codex/gimmick-person-skill`。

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

## 5. 試験

変更前の同等の試験では、発技トラック・着任コマでの溜め・飛翔・指定先への命中が失敗した。実装後は以下を確認した。

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| ギミックの部隊命令（1920×1080・2画面） | 48 | 0 | |
| ギミックの部隊命令（画面なし） | 38 | 0 | |
| 戦闘途中の増援 | 16 | 0 | |
| 発動条件Lua | 22 | 0 | |
| 命中Lua | 50 | 0 | |
| 弾の連射 | 18 | 0 | |
| check_determinism | 合格 | 0 | cb28a9fe94cc8b20 |
| check_switch | 合格 | 0 | cff916ab0a8e1e91 |
| check_strategy | 合格 | 0 | dcedb91280542acf |
| check_climb | 15 | 0 | 13ab8986ad71cb77 |
| check_effects | 22 | 0 | 82ce807572a4cf71 |
| check_terrain_effects | 16 | 0 | e98d8714e5bed192 |
| check_move_types | 20 | 0 | e451754a4e21329a |

照合値7本一致。範囲検査 OK 12、NG 0。
