# 設置技が消えた地点から次の技を出す

[Issue #893](https://github.com/ButaMonky/vahren-extension/issues/893) の続き。起点は `ff61e0eb`、作業枝は `codex/ground-field-expiry-followup`、作業場所は `%TEMP%/vahren-vt-coverage-followup`。

- 「技を作る」の設置技に「消えたときの最初の候補」を追加した。設置技と追尾弾を同じ一覧に最大8種類登録し、順番・抽選・同時発生を選べる。追尾弾は持続の終点から射程内の最寄りの敵を追う。設置技は元の中心に置き、最初の判定は次の刻みに行う。
- 単独で出した設置技と、追尾弾から置いた設置技に同じ設定を使う。元の標的が倒れても設置技は固定地点で持続する。変身で取り除かれた設置技の終了派生は発動しない。
- 最大4段までの連鎖、候補ごとの命中Lua・粒子・戦闘ログ、威力の引き継ぎには従来の連鎖処理を使う。設置技に終了派生がある途中保存は版12。起点になった設置技と派生先の対応を読み込み時に検査する。
- 対象は持続の自然終了。周期判定や最初の設置時を条件にする経路、追尾弾・設置技以外を派生先にする経路は #893 に残す。

![焚き火が消え、次の設置技「残り火」が発生した下見](images/2026-12-05_issue-893-ground-expiry.png)

## 確認

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 設置技を単独で使用し、制作・下見・通常出撃・移設・保存再開（1920×1080） | 25 | 0 |
| 追尾弾から置いた設置技を、制作・下見・通常出撃・移設・保存再開（1920×1080） | 25 | 0 |
| 従来の子弾・孫弾・設置技を使った制作、実戦と再開（1920×1080） | 37 | 0 |
| 派生戦闘。消滅地点、元の標的の戦闘不能、変身と保存再開を含む | 101 | 0 |
| 命中Lua・制作検査。終了時に出た2種類の技と循環を区別 | 50 | 0 |
| 旧DLLが作った版11を開き、継続結果を比較 | 2 | 0 |

画面試験では、追尾弾を出す刻みと次の設置技を表示する刻みを順に確認した。追尾弾が発生地点にいる敵へすぐ命中する場合も、両方の発生を確認できる。追尾弾から置いた単一の設置技にもネイティブ下見を使い、消滅後の派生まで時間軸に含めた。

Windows向けビルドは `scons platform=windows target=template_release use_mingw=yes`。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。Linux同梱版は [#475](https://github.com/ButaMonky/vahren-extension/issues/475)。

手で確認するには、設置技の「消えたとき」の一覧に別の設置技と追尾弾を足し、「同時に出す」を選ぶ。時間軸を持続の終わりまで進め、元の円が消えた地点から次の技が出ることを見る。通常出撃では最初の設置が残っているうちに保存し、再開して一度だけ派生することを確認する。


```text
check_determinism  成功 合格  失敗 0  cb28a9fe94cc8b20
check_switch  成功 合格  失敗 0  cff916ab0a8e1e91
check_strategy  成功 合格  失敗 0  dcedb91280542acf
check_climb  成功 15  失敗 0  13ab8986ad71cb77
check_effects  成功 22  失敗 0  82ce807572a4cf71
check_terrain_effects  成功 16  失敗 0  e98d8714e5bed192
check_move_types  成功 20  失敗 0  e451754a4e21329a
check_skill_impact_followup_battle  成功 25  失敗 0
check_skill_impact_followup  成功 8  失敗 0
check_projectile_volley  成功 18  失敗 0
```

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_checkpoint.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

変更範囲検査　結果：OK 16 件、NG 0 件
