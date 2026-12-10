# 戦闘ギミックで戦闘不能地点から発技する

## 1. まとめ

ギミックの「戦闘不能地点から発技」で、倒れた人材の位置から技を使う。狙う人材か区域を指定でき、どちらも空欄なら倒れた地点に設置できる。台本の開始条件を戦闘不能に設定すると、戦闘が続いている場合は戦闘不能の確定後、次の刻みに発動できる。

![真上と斜めの2画面で戦闘不能地点からの発技を設定](images/2026-12-05_issue-915-defeated-skill.png)

## 2. 実装と確認

| 項目 | 結果 |
| --- | --- |
| 作者画面 | 1920×1080の真上と斜めで人材・技を指定。地図と台本を開き直し、戦闘で倒れた地点に設置した。 |
| Luaと発技 | 戦闘不能を条件にした台本では、その次の刻みに倒れた本人の位置から一度だけ発技。本人の体力は0のまま。追尾弾は名前で指定した相手にだけ命中。 |
| 発技の継続 | 戦闘不能より前の連射を中断する既存の処理を維持。新しく始めた死後発技の溜めは最後まで進む。 |
| 途中保存 | 戦闘不能確定と発技の間、死後発技の溜め中の両方から再開。同じ地点、同じ相手、同じ命中回数で一致。 |
| 地図切替 | 別の戦場に移ると以前の地点を無効にする。旧DLLで保存した版15の区域連射も同じHP・照合値で再開。 |

このトラックを持つ戦闘だけ版16で保存する。C++の `enable_defeated_skills()` で地点の記録を有効にし、`queue_defeated_skill(caster, target, point, profile)` に発技を予約する。旧来の勝敗確定後は台本を終了する。回復や術者が動く近接技は生存中の発技トラックを使う。死後発技は通常の再使用待ちを引きずらず、発動条件Luaと狙いの可否を判定する。明示された技の溜め、連射、硬直は通常の技と同様に続く。

## 3. 手で確認する

ギミックで台本を新しく用意する。「発生条件（Lua）」に `return battle_person_state("harbor_guard") == "defeated"` を入れる。人材IDは作品に合わせる。「戦闘不能地点から発技」を時刻0に置き、人材と作品の技IDを選ぶ。照準を両方空けて設置技を使うと、倒れた本人の地点に設置される。

## 4. 組み立てと変更範囲

作業場所 `%TEMP%/vahren-vt-coverage-followup`、起点 `0610fba3`、作業枝 `codex/gimmick-defeated-skill`。C++の戦闘・保存・つなぎとWindows DLL、ギミックの定義・編集・実行、戦闘の人材照合、関連試験、報告書と画面写真。検証はWindows版で、Linuxのバイナリは未更新。

MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。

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

変更前は戦闘不能地点への設置に関する追加試験2件が失敗。変更後は以下の通り。

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| ギミックの部隊命令（1920×1080・2画面） | 99 | 0 | |
| ギミックの部隊命令（画面なし） | 83 | 0 | |
| 戦闘途中の増援 | 16 | 0 | |
| 技の発動条件Lua | 22 | 0 | |
| 弾の連射 | 18 | 0 | |
| 時間切れ | 45 | 0 | |
| 旧DLLで保存した版15の指定技 | 1 | 0 | 0a5d5484b7007034 |
| check_determinism | 合格 | 0 | cb28a9fe94cc8b20 |
| check_switch | 合格 | 0 | cff916ab0a8e1e91 |
| check_strategy | 合格 | 0 | dcedb91280542acf |
| check_climb | 15 | 0 | 13ab8986ad71cb77 |
| check_effects | 22 | 0 | 82ce807572a4cf71 |
| check_terrain_effects | 16 | 0 | e98d8714e5bed192 |
| check_move_types | 20 | 0 | e451754a4e21329a |

照合値7本一致。範囲検査 OK 13、NG 0。通常出撃から帰還までを一つの作者見本で通す検証は [#915](https://github.com/ButaMonky/vahren-extension/issues/915) に記録する。
