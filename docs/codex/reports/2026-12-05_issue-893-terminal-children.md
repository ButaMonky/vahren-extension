# 追尾弾の命中・射程切れから追尾子弾を放つ

[Issue #893](https://github.com/ButaMonky/vahren-extension/issues/893) の続き。起点は `30d6c8a3`、作業枝は `codex/projectile-terminal-children`、作業場所は `%TEMP%/vahren-vt-coverage-followup`。

- 「技を作る」で「命中時の子弾」「射程切れの子弾」をそれぞれ最大8種類指定できる。候補を並べ替え、順番・抽選・同時発射と、術者の攻撃力に対する子弾の威力を指定する。順番は術者と発生条件ごとに先頭から繰り返す。
- 命中した位置か弾が射程を使い切った位置から発射する。元の標的が生存していて子弾の射程内なら追い続け、そうでなければ射程内で最も近い敵を選ぶ。同距離ならユニット番号順。元の標的が飛行中に消えた場合や、発射地点から追える敵がいない場合は子弾が出ない。
- 下見に候補名を色分けして表示し、命中ガイドは実際に当たった敵の座標を使う。子弾には選んだ技の飛び方・爆風・命中Luaを適用する。通常戦闘の命中ログにも候補名が出る。
- 版9の戦闘途中保存には、発射済みの候補と次に順番で選ぶ候補を保持する。旧版8を読み直し、続きの結果が同じことを確かめた。
- 設置技と子弾は同じ条件で併用でき、それぞれの欄で設定する。同じ候補一覧で異なる種類の技を順番・抽選に混ぜる機能と、子弾からさらに派生する技は残る。

![射程切れの位置から放つ2種類の追尾子弾を下見](images/2026-12-05_issue-893-terminal-children.png)

## 確認

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 命中で発射する子弾の制作・下見・作品移設・通常出撃と保存再開（1920×1080） | 43 | 0 |
| 射程切れで発射する子弾の制作・下見・作品移設・通常出撃と保存再開（1920×1080） | 43 | 0 |
| 従来の飛行中に出す子弾と設置技の制作・出撃（1920×1080） | 45 | 0 |
| 派生戦闘。発射位置、3方式、標的消失、再開、予備の敵への命中ガイド | 84 | 0 |
| 命中Luaなど。各終点から出た候補に別々の効果を適用 | 40 | 0 |
| 旧DLLが作った版8の途中保存を読み、続行結果を比較 | 2 | 0 |

試験データの攻め側の行動順を上げ、戦略画面のばらつきによって試験開始時の手番が変わらないようにした。従来の子弾が親弾より先に当たる場合は、試験が親弾の着弾時刻だけを拾うようにした。行動順の設定は試験作品にだけ書いた。

手で確かめるには、速さの違う追尾弾を2つ作って親弾の「射程切れの子弾」に登録する。「同時発射」を選び、下見を「射程を使い切る例」にして再生位置を進める。通常出撃では親弾が消えた直後に保存し、再開して子弾の着弾を確認する。

Windows向けビルドは `scons platform=windows target=template_release use_mingw=yes`。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5 `27d9dd2`。Linux同梱版は [#475](https://github.com/ButaMonky/vahren-extension/issues/475)。

```text
check_determinism  成功 合格  失敗 0  cb28a9fe94cc8b20
check_switch  成功 合格  失敗 0  cff916ab0a8e1e91
check_strategy  成功 合格  失敗 0  dcedb91280542acf
check_climb  成功 15  失敗 0  13ab8986ad71cb77
check_effects  成功 22  失敗 0  82ce807572a4cf71
check_terrain_effects  成功 16  失敗 0  e98d8714e5bed192
check_move_types  成功 20  失敗 0  e451754a4e21329a
check_extended_skill_hit_lua  成功 40  失敗 0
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
scons: `C:\Users\Saito\AppData\Local\Temp\vahren-vt-coverage-followup\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll' is up to date.
scons: done building targets.
```

変更範囲検査　結果：OK 18 件、NG 0 件
