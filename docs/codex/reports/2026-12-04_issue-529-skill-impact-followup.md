# 追尾弾の着弾後に設置技を出す

## 制作と操作

1. 戦略マップの「技を作る」で「地面に残る技」を作ります。半径、残る時間、命中の間隔、追加の状態、粒子はその技で設定できます。
2. 追尾弾の「着弾後に出す設置技」で選び、「着弾からの遅れ（秒）」を設定します。下見は静止した相手を基準に、発動待ちの表示と水色の範囲を出します。戻しても同じ時刻には同じ下見を出します。
3. 追尾弾を人材に割り当てて作品を保存し、通常出撃します。粒子がなくても命中と発動順は同じです。

## 決めたこと

- 追尾弾が実際に当たった場所を使います。遅れ0秒は命中と同じ刻み、正の遅れは戦闘の刻みに切り上げます。
- 発射済みの弾は、術者が倒れたあとも既存の追尾を続けます。相手が先に消えるか、飛距離を使い切った弾からは予約しません。決着や地図の切り替えで予約と円を消します。
- 設置技の状態と直撃の状態を別に適用します。予約・発動中の円は着弾順で最大256件です。参照している設置技を削除するには、先に追尾弾から外します。
- 予約を設定した戦闘はネイティブの保存を版2にし、従来の技だけの記録は版1のまま保存します。作品と地図の形式はそのままです。
- この作業は追尾弾を起点にしました。貫通・多段・連鎖はそれぞれの命中通知から同じ予約につなぐ後続です。Linux版のバイナリの更新は #475 です。

## 確認

- Windows 1920×1080の専用試験は31成功、0失敗。技と粒子を制作画面で選び、実際に出撃するイサに割り当てました。作品を保存して開き直し、通常出撃後に着弾直後のF5で保存し、タイトルのロード画面で移設先の作品を選びました。再開後に円と粒子が1件だけ現れました。描画ありの戦闘と描画なしの対照で、刻みごとの照合値と命中順が一致しました。
- 戦闘専用試験は位置、円内外の敵味方、状態、移動する標的、射程・飛距離切れ、対象の消失、術者の死亡、戦闘終了、地図の切替、予約の再開を確認しました。段階的な下見と戦闘は同じ30刻みの換算を使います。戦闘の範囲と状態の比較は専用試験で行いました。
- 旧DLLが書き出した版1の保存を新版で開き、45刻み、照合値 bbadf5a75e2e2b1a が一致しました。旧版で通常タイトルから再開できた比較でも、今回の設置技だけ発動しないことを確認しました。
- 実画面では制作欄と下見を目視しました。自動試験は画面のボタンや選択通知を使い、戦闘の円・粒子は状態を確認しました。OSの物理ポインターや描画品質ごとの比較は行っていません。

![1920×1080で追尾弾の着弾後を下見](images/2026-12-04_skill-impact-followup.png)

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| editor_skill_impact_followup（Windows実画面） | 31 | 0 | |
| check_skill_impact_followup | 8 | 0 |  |
| check_skill_impact_followup_battle | 25 | 0 |  |
| check_homing_impact_splash | 27 | 0 |  |
| check_ground_skill | 11 | 0 |  |
| check_battle_checkpoint | 26 | 0 |  |
| check_determinism | 合格 | 0 | cb28a9fe94cc8b20 |
| check_strategy | 合格 | 0 | dcedb91280542acf |
| check_climb | 15 | 0 | 13ab8986ad71cb77 |
| check_effects | 22 | 0 | 82ce807572a4cf71 |
| check_terrain_effects | 16 | 0 | e98d8714e5bed192 |
| check_move_types | 20 | 0 | e451754a4e21329a |
| check_switch | 合格 | 0 | cff916ab0a8e1e91 |

## Windowsの組み立て

MinGW-w64 16.2.0、SCons 4.11.1、godot-cpp 4.5 27d9dd23。Windows DLLのSHA-256は 3b7808626bbb353384d030927b7c38529ef33c88172c206977fa45e301310d98。

```text
scons platform=windows target=template_release use_mingw=yes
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
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o C:\Users\Saito\AppData\Local\Temp\vahren-skill-impact-followup-529\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_checkpoint.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  C:\Users\Saito\AppData\Local\CodexCpp\godot-cpp-4.5\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,C:\Users\Saito\AppData\Local\Temp\vahren-skill-impact-followup-529\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library C:\Users\Saito\AppData\Local\Temp\vahren-skill-impact-followup-529\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

## 変更範囲

```text
OK  docs/codex/reports/2026-12-04_issue-529-skill-impact-followup.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_skill-impact-followup.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_checkpoint.cpp（許可：prototypes/09_strategy/native/core/battle_checkpoint.cpp）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/battle_skill_particles.gd（許可：prototypes/09_strategy/scripts/battle_skill_particles.gd）
OK  prototypes/09_strategy/scripts/battle_view.gd（許可：prototypes/09_strategy/scripts/battle_view.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_authoring.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_authoring.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_battle.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_battle.gd）
OK  prototypes/09_strategy/tests/check_skill_impact_followup.gd（許可：prototypes/09_strategy/tests/check_skill_impact_followup.gd）
OK  prototypes/09_strategy/tests/check_skill_impact_followup_battle.gd（許可：prototypes/09_strategy/tests/check_skill_impact_followup_battle.gd）
OK  prototypes/09_strategy/tests/editor_skill_impact_followup.gd（許可：prototypes/09_strategy/tests/editor_skill_impact_followup.gd）
結果：OK 18 件、NG 0 件
```
