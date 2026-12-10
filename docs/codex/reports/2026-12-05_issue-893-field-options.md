# 追尾弾から出す設置技の候補を選ぶ

[Issue #893](https://github.com/ButaMonky/vahren-extension/issues/893) の続き。起点は `888cbaa5`、作業枝は `codex/projectile-field-options`、作業場所は `%TEMP%/vahren-vt-coverage-followup`。

- 「技を作る」で、追尾弾の命中時・射程切れ・飛行中に最大8種類ずつの設置技を指定できる。追加・削除・並べ替えができ、各条件に遅れまたは間隔と、順番・抽選・同時に設置を設定する。
- 順番は、命中と射程切れでは術者と条件ごと、飛行中は弾ごとに先頭から繰り返す。抽選は各発生で同じ確率で1種類を選ぶ。同時に設置する枠が足りなければ、その回は全候補の設置を見送る。
- 下見は戦闘と同じネイティブ処理で候補の名前と範囲を色分けする。通常戦闘では候補ごとの命中Lua・状態効果・粒子・命中ログを使う。候補付きの戦闘を途中保存すると、版8に予約、選択済みの候補、術者の順番、抽選の状態を記録する。
- 既存の単一の設置技と子弾は引き続き使える。複数候補として登録できる発生先は設置技。追尾子弾は前のPRで追加した「飛行中の子弾」欄から別に登録する。着弾や射程切れで追尾子弾を出す経路や、異なる種類の技を一つの候補欄に混ぜる経路は #893 に残す。

![射程切れで出す2種類の設置技を色分けした下見](images/2026-12-05_issue-893-field-options.png)

## 確認

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 命中で設置する候補の制作・下見・作品移設・通常出撃と保存再開（1920×1080） | 41 | 0 |
| 射程切れで設置する候補の制作・下見・作品移設・通常出撃と保存再開（1920×1080） | 39 | 0 |
| 既存の単一設置技の制作から通常出撃と保存再開（1920×1080） | 36 | 0 |
| 旧DLLの版7の飛行中セーブと続行結果の比較 | 2 | 0 |

最初の画面試験では、下見の時間軸が射程切れ直後で止まり、候補の遅れと持続時間が収まらなかった。候補の設定を時間軸の長さに含めた。低い更新頻度では1刻み未満の設置間隔を1刻みとして扱い、順番を飛ばさない。

## 手で確かめる方法

1. 半径や粒子の異なる設置技を2つ作る。
2. 追尾弾の「射程切れの設置技」を選び、「設置技の候補」を開いて2つ目を足し、「同時に設置」を選ぶ。
3. 下見を「射程を使い切る例」にして再生位置を動かし、色の違う円と名前を確かめる。
4. 人材に割り当てて通常出撃し、弾が消えた直後に保存して再開する。設定した遅れの後に設置される。


## ネイティブと回帰

Windows向けビルドは `scons platform=windows target=template_release use_mingw=yes`。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。Linux同梱版は [#475](https://github.com/ButaMonky/vahren-extension/issues/475)。

```text
check_determinism  成功 合格  失敗 0  cb28a9fe94cc8b20
check_switch  成功 合格  失敗 0  cff916ab0a8e1e91
check_strategy  成功 合格  失敗 0  dcedb91280542acf
check_climb  成功 15  失敗 0  13ab8986ad71cb77
check_effects  成功 22  失敗 0  82ce807572a4cf71
check_terrain_effects  成功 16  失敗 0  e98d8714e5bed192
check_move_types  成功 20  失敗 0  e451754a4e21329a
check_skill_expiry_followup_battle  成功 71  失敗 0
check_extended_skill_hit_lua  成功 38  失敗 0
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
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

変更範囲検査　結果：OK 19 件、NG 0 件
