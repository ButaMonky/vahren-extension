# 設置技と追尾子弾を同じ候補一覧から出す

[Issue #893](https://github.com/ButaMonky/vahren-extension/issues/893) の続き。起点は `3b65b23c`、作業枝は `codex/projectile-mixed-followup`、作業場所は `%TEMP%/vahren-vt-coverage-followup`。

- 「技を作る」の「派生候補を混ぜる」で命中時・射程切れ・飛行中を選び、一つの候補一覧に設置技と追尾弾を合わせて最大8種類まで登録できる。「順番」は一覧全体を上から繰り返し、「抽選」は1回につき1種類を選ぶ。「同時に出す」は両方を同じ刻みに発生させる。
- 混在一覧に候補がある条件だけ、その一覧を優先する。元の個別設定は一覧を空にすると再び使える。命中・射程切れの混在候補は終点で即時に出る。飛行中は一覧に共通の間隔を使う。設置技の持続・命中Lua・粒子、追尾弾の飛び方・命中Luaは候補の設定を使う。
- 下見で設置範囲と子弾を同時に見られる。場に残る設置技と飛行中の子弾の候補番号は既存の形式で扱い、混在一覧を使う戦闘だけ途中保存を版10にする。
- 今回扱った候補の種類は設置技と追尾弾。子弾からの再派生や、ほかの種類の技を候補に含める作業は #893 に残す。Windows向けの新しい戦闘ライブラリで混在一覧の下見・出撃・版10の再開を確認した。Linux同梱版は [#475](https://github.com/ButaMonky/vahren-extension/issues/475)。

![射程切れから同時に出した設置範囲と追尾子弾](images/2026-12-05_issue-893-mixed-followup.png)

## 確認

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 命中時に使う一覧の制作・下見・作品移設・通常出撃と保存再開（1920×1080） | 39 | 0 |
| 射程切れで使う一覧の制作・下見・作品移設・通常出撃と保存再開（1920×1080） | 39 | 0 |
| 従来の個別候補による終点の子弾と設置技（1920×1080） | 43 | 0 |
| 派生戦闘。3方式、飛行中の順番、版10の続行 | 90 | 0 |
| 命中Luaなど。同じ一覧の設置技と子弾の効果を区別 | 41 | 0 |
| 旧DLLが作った版9の途中保存を読み、続行結果を比較 | 2 | 0 |

戦闘ログは、戦闘が検証した後の候補名を使う形にし、不正な候補データをログ側で読み直さないようにした。UIでは候補名に「設置技」「追尾弾」を添えた。

手で確かめるには、設置技と追尾弾を1種類ずつ作り、親の追尾弾の「派生候補を混ぜる」から射程切れの同じ一覧に足す。「同時に出す」と「射程を使い切る例」を選んで再生位置を進める。通常出撃では親弾の飛行中に保存し、再開して設置範囲と子弾が同じ刻みに出ることを確認する。

Windows向けビルドは `scons platform=windows target=template_release use_mingw=yes`。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。


```text
check_determinism  成功 合格  失敗 0  cb28a9fe94cc8b20
check_switch  成功 合格  失敗 0  cff916ab0a8e1e91
check_strategy  成功 合格  失敗 0  dcedb91280542acf
check_climb  成功 15  失敗 0  13ab8986ad71cb77
check_effects  成功 22  失敗 0  82ce807572a4cf71
check_terrain_effects  成功 16  失敗 0  e98d8714e5bed192
check_move_types  成功 20  失敗 0  e451754a4e21329a
check_skill_expiry_followup_battle  成功 90  失敗 0
check_extended_skill_hit_lua  成功 41  失敗 0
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
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

変更範囲検査　結果：OK 17 件、NG 0 件
