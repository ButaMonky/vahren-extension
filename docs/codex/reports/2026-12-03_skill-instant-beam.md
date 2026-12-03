# 技エディターの即時光線

## 1. まとめ

「光線を追加」で、発動した刻みに発射点から終点までの幅に触れた敵へ一度ずつ当たる技を作れる。既存の貫通弾と接触計算を共用し、下見でも同じ式を使う。

| 項目 | 内容 |
| --- | --- |
| 制作 | 確認済み。射程・幅・発射点の前後と左右をマス単位で設定 |
| 下見 | 確認済み。0〜2コマを移動し、発動コマの範囲と命中した標的を表示 |
| 保存・割り当て | 確認済み。「水路を照らす光」を保存し、再読込してイサに割り当て、割り当てを保存 |
| 通常戦闘 | 確認済み。イサの光線が発動した刻みに命中し、画面に短い残光を表示 |
| 既存技 | 確認済み。貫通弾・跳ね返る弾の接触、連射と骨の発射演出の回帰試験が合格 |

## 2. 変更と公開関数

| ファイル | 内容 |
| --- | --- |
| `scripts/combat_skill.gd`、`scripts/strategy/combat_skill_editor.gd` | `CombatSkill.instant_beam(name)` で初期値を作り、入力・検査・保存・コマ下見を既存の技エディターにつないだ |
| `native/core/battle_core.{h,cpp}`、`native/godot/battle_native.{h,cpp}` | 接触順と地図端処理を共用。 `get_instant_beams()` は当該刻みの使用者・始点のXY・終点のXY・幅を6値ずつ返す。 `preview_beam_hits(始点, 終点, 幅, 標的座標, 標的半径)` は接触順の標的番号を返す |
| `scripts/battle_view.gd`、`bin/libbattle.windows.x86_64.dll` | 通常戦闘で判定した線分を描き、Windows の通常起動で使えるようリリース版を組み立てた |
| `tests/check_instant_beam.gd`、`tests/editor_instant_beam.gd` | 命中境界・下見との一致・保存と再読込・人材編成・通常戦闘 |

上記のファイルは `prototypes/09_strategy/` 配下。

## 3. 試験と計測

変更範囲の検査は OK 11 件、NG 0 件。Issue #229 の範囲を一時ファイルの `scope` に写し、`tools/check_scope.py` で `origin/prototypes-02-09` と比較した。

Godot 4.7.2 で `tools/run_tests.ps1` に次の17本を指定した。

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| `check_instant_beam` | 14 | 0 | |
| `editor_instant_beam` | 21 | 0 | |
| `check_piercing_shot` | 13 | 0 | |
| `check_piercing_skill_editor` | 13 | 0 | |
| `editor_piercing_battle_view` | 6 | 0 | |
| `check_ricochet_shot` | 17 | 0 | |
| `check_projectile_muzzle` | 19 | 0 | |
| `editor_projectile_muzzle` | 25 | 0 | |
| `check_projectile_volley` | 16 | 0 | |
| `check_combat_skill_editor` | 10 | 0 | |
| `check_determinism` | 合格 | 0 | `cb28a9fe94cc8b20` |
| `check_switch` | 合格 | 0 | `cff916ab0a8e1e91` |
| `check_strategy` | 合格 | 0 | `dcedb91280542acf` |
| `check_climb` | 15 | 0 | `13ab8986ad71cb77` |
| `check_effects` | 22 | 0 | `82ce807572a4cf71` |
| `check_terrain_effects` | 16 | 0 | `e98d8714e5bed192` |
| `check_move_types` | 20 | 0 | `e451754a4e21329a` |

- 即時光線の平地試験では、始点 `(3, 6.5)` から終点 `(7, 6.5)` までの幅1.4マスに入った2体が、下見と同じ順に発動コマで命中した。各20ダメージ。前・次のコマの命中は0。
- 通常戦闘「水路と時計塔の街」では、保存した設定の光線が29コマ目に発動し、相手の体力が60.00から47.67に減った。
- 貫通弾の発射後の命中コマは、静止した同じ3体に対して下見が4・8・12、実戦が4・7・11。下見が標的の中心までの距離、実戦が体の縁への接触を見ているため、2体は実戦で1コマ早い。今回は測定まで。
- 制作と戦闘の確認画像2枚を目視した。ローカルの `%TEMP%\vahren-instant-beam-editor.png`、`%TEMP%\vahren-instant-beam-battle.png`。
- 初回の画面試験で塗りつぶした円に輪郭幅を渡す警告が出たため、その引数を修正した。画像保存を省いた再確認は成功19、失敗0、警告0。試験ログは `%TEMP%\vahren-instant-beam-tests-dec03`。

## 4. 画面で確かめる

見本「水路を照らす光」は射程8.25、幅1.25、発射点は前に0.25、右に0.50。単位はすべてマス。

1. 戦略エディターで「技を作る…」→「光線を追加」。名前、射程、幅、発射点の前後・左右を調整する。
2. 下見のつまみを1コマへ移して、範囲と黄色の命中印を確認する。左・右キーで前後のコマへ移動できる。
3. シナリオを保存して開き直し、技の一覧から作った光線を選択する。
4. 人材を選んで「選んだ人材に割り当てる」。その人材を通常戦闘に出し、発動時の残光と敵の体力を確認する。

## 5. 決定と残った点

- 幅は線に直交する全幅で、両端は丸い。発射点の前後・左右は使用者の向きを基準にする。地図の端では発射点と光線の軸を地図内に収める。
- 照準は軸方向の距離で決め、実際の命中は幅と敵の体の接触で決まる。左右のずれを使うと、照準した敵から外れて別の敵に当たる場合がある。
- 既存の骨指定は飛び道具の絵を動かす仕組みのため、光線ではマス単位の発射点を使った。下見の標的は静止した例。通常戦闘は各刻みの移動後の位置で判定する。
- 戦略の出撃データでイサに技が渡ることを確認し、通常戦闘は水路マップの固定配置で測った。戦略画面からの自動配置や遷移は今回の測定範囲外。
- Windows 用リリース DLL を含めた。Linux で光線を使うには Linux 用の戦闘機能を組み立て直す必要がある。
- C++ 4ファイルと Windows DLL の範囲は、着手済みの作業として Issue #229 に記録し、本体 Codex に確認を依頼した。

## 6. 作業元とコミット

- 作業元 `origin/prototypes-02-09`、`6fa391bf8636df5eb355e8154a236ed736a3ab69`。
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-skill-instant-beam-dec03`、ブランチ `codex/skill-instant-beam`。
- 実装コミット `80f23c6`「発動したコマで命中する光線を技エディターに追加する」。報告書はその次の「即時光線の制作・通常戦闘の試験結果を記録する」。
- 担当と引き継ぎは [Issue #229](https://github.com/ButaMonky/vahren-extension/issues/229)。

## 7. Windows ビルド

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。作業場所と SDK の絶対パスをそれぞれ `<作業場所>`・`<godot-cpp>` に省略した。

```text
scons platform=windows target=template_release use_mingw=yes
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `<godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o <godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,<作業場所>\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```
