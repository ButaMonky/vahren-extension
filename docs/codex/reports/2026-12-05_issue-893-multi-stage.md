# 追尾子弾から孫弾と次の設置技を出す

[Issue #893](https://github.com/ButaMonky/vahren-extension/issues/893) の続き。起点は `4eff8f50`、作業枝は `codex/projectile-multi-stage`、作業場所は `%TEMP%/vahren-vt-coverage-followup`。

- 「技を作る」で親の追尾弾の「子弾の先も派生」を有効にすると、子弾自身の命中時・射程切れ・飛行中の候補も使う。下見では孫弾と設置範囲に名前を出し、命中ガイドにはその弾の爆風の半径を使う。
- 親弾から先の派生は最大4段、出撃時に固定する派生元は16種類、候補は合計128件。循環する参照と深すぎる連鎖は制作の検査で止める。派生した子弾の威力は、それまでの弾の威力に各段で設定した割合を掛ける。通常の個別候補と混在候補の選び方を使える。
- 連鎖を使う戦闘の途中保存は版11。飛行中の子弾と孫弾、遅れ付きの設置予約、各段の順番を保持する。孫弾と設置技は、それぞれの命中Luaと戦闘ログに対応する。設置技の設置・命中粒子も候補単位で扱う。
- 今回の派生先は追尾弾と設置技。設置技からさらに派生する経路と、別種の技を途中に入れる経路は #893 に残す。

![射程切れから子弾・孫弾を経て設置範囲が現れた下見](images/2026-12-05_issue-893-multi-stage.png)

## 確認

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 親・子・孫の制作、下見、通常出撃、作品移設、保存再開（1920×1080） | 38 | 0 |
| 従来の混在候補の制作・通常出撃・保存再開（1920×1080） | 38 | 0 |
| 派生戦闘。子弾の飛行・射程切れ・着弾、遅れ付き予約を含む再開 | 96 | 0 |
| 命中Luaなど。孫弾・設置技の効果、循環と4段超えの検査 | 46 | 0 |
| 旧DLLが作った版10の途中保存を読み、続行結果を比較 | 2 | 0 |

Windows向けビルドは `scons platform=windows target=template_release use_mingw=yes`。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。Linux同梱版は [#475](https://github.com/ButaMonky/vahren-extension/issues/475)。

手で確認するには、親弾の射程切れで子弾、子弾の命中で孫弾、孫弾の命中で設置技を設定する。親弾で「子弾の先も派生」を入れ、射程切れの例を再生する。通常出撃で親弾の飛行中に保存し、再開して孫弾と設置技まで出ることを見る。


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
Compiling shared core\battle_core.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

変更範囲検査　結果：OK 19 件、NG 0 件
