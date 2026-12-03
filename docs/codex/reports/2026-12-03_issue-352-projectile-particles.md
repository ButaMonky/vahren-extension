# Issue #352　追尾・貫通・跳弾・連鎖の粒子

## 1. まとめ

| 仕様 | 対応 |
| --- | --- |
| 技の設定 | 4種類の弾に「発射の粒子」「命中の粒子」を別々に設定し、設定値を作品に保存する |
| 発射 | 実際の発射点から表示する。骨や発射粒子を設定した型だけ戦闘側で記録し、両方を設定しても1行にする |
| 命中 | 実際に命中した相手の足元で、命中のたびに表示する。連射・貫通・連鎖もそれぞれの通知を使う |
| 旧ライブラリ | 発射粒子に対応しているか判別する。古い戦闘ライブラリでは命中粒子と骨の光が使え、発射粒子に必要な再ビルドを戦闘開始時に通知する |
| 戦闘・表示 | 光線は従来の保存項目で、発射と同じ刻みの命中を読む。戦闘の計算・乱数・地図形式は従来どおり |

## 2. 変更と呼び出し

| ファイル | 役割 |
| --- | --- |
| `native/core/battle_core.h/.cpp` | 共通の発射処理に型ごとの表示通知条件を追加 |
| `native/godot/battle_native.h/.cpp` | `supports_projectile_particle_launches()` を公開。既存の発射通知配列を共有 |
| `bin/libbattle.windows.x86_64.dll` | Windows用戦闘ライブラリ |
| `scripts/combat_skill.gd`、`scripts/strategy/combat_skill_editor.gd` | 設定を選び、検査して作品に保存する。壊れた値を `CombatSkill.particle_problem()` で判別 |
| `scripts/battle_view.gd`、`scripts/battle_skill_particles.gd` | 同じ発射通知を骨演出と粒子で共有し、実命中した相手の足元を使う |
| `tests/editor_projectile_particle_presets.gd` | 技の作成から通常戦闘、別のユーザーデータでの再生まで確認 |

## 3. 確認結果

Godot 4.7.2 で新しい Windows DLL を使い、隔離したユーザーデータで確認した。

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| `editor_projectile_particle_presets` | 36 | 0 |  |
| `editor_beam_particle_presets` | 31 | 0 |  |
| `editor_projectile_muzzle` | 25 | 0 |  |
| `check_projectile_volley` | 16 | 0 |  |
| `check_determinism` | 合格 | 0 | `cb28a9fe94cc8b20` |
| `check_switch` | 合格 | 0 | `cff916ab0a8e1e91` |
| `check_strategy` | 合格 | 0 | `dcedb91280542acf` |
| `check_climb` | 15 | 0 | `13ab8986ad71cb77` |
| `check_effects` | 22 | 0 | `82ce807572a4cf71` |
| `check_terrain_effects` | 16 | 0 | `e98d8714e5bed192` |
| `check_move_types` | 20 | 0 | `e451754a4e21329a` |
| 旧 Windows DLL の互換経路（専用試験の legacy） | 11 | 0 | |

- 通常戦闘の 1920×1080 実画面で発射点の朱と相手の足元の桃を確認。カメラの移動と拡大後も同じ地図位置に表示した。
- 4弾種、骨付きとの混在、空振り、複数対象、3連射と中断、設定なし・命中のみの技を確認した。専用試験は移動した作品をプリセット未登録の別プロセスでも再生した。
- 実装前は骨なし発射通知と能力の4弾種計8件が失敗し、従来の命中など8件が成功した。旧 DLL の互換試験では、発射粒子に再ビルドが必要という警告を確認した。
- 範囲検査は Issue #352 の許可範囲を入力して実行した。結果は OK 11 件、NG 0 件。

## 4. 画面で確かめる手順

1. 戦略マップの「技を作る…」で追尾弾、貫通弾、跳ね返る弾、連鎖弾のいずれかを選ぶ。
2. 発射と命中の粒子を別々に選び、その技を人材に割り当てて保存する。
3. 通常戦闘で発射し、発射点と命中した相手の足元にそれぞれの粒子が出ることを確かめる。

## 5. 決定・残り

- 発射粒子は地図上の発射座標を使う。骨を設定すると、既存の骨の光も同時に表示する。
- Windows 以外で骨を指定せずに発射粒子を使うには、戦闘ライブラリをこのソースから組み立てる必要がある。
- #293 はほかの技の確認を続ける。

## 6. 作業場所・コミット

- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-293-event-audit-8ef7e8d`
- 起点 `6cdadae89ff8185813c4d1e7d5f4b0c770434055`
- `e0d7505` 四種の弾に実発射と実命中の粒子を付ける。

## 7. Windows ビルド

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。

作業場所と SDK の絶対パスを短縮した。

```text
scons platform=windows target=template_release use_mingw=yes

Compiling <godot-cpp>\gen\src\classes\lightmapper_rd.cpp ...
Compiling <godot-cpp>\gen\src\classes\visual_shader_node_texture_sdf.cpp ...
Compiling <godot-cpp>\gen\src\classes\option_button.cpp ...
Compiling <godot-cpp>\gen\src\classes\text_line.cpp ...
Compiling <godot-cpp>\gen\src\classes\resource_importer_wav.cpp ...
Compiling <godot-cpp>\gen\src\classes\geometry2d.cpp ...
Compiling <godot-cpp>\gen\src\classes\audio_stream_randomizer.cpp ...
Compiling <godot-cpp>\gen\src\classes\rigid_body2d.cpp ...
Compiling <godot-cpp>\gen\src\classes\generic6_dof_joint3d.cpp ...
Compiling <godot-cpp>\gen\src\classes\rd_pipeline_specialization_constant.cpp ...
Compiling <godot-cpp>\gen\src\classes\label_settings.cpp ...
Compiling <godot-cpp>\gen\src\classes\panorama_sky_material.cpp ...
Compiling <godot-cpp>\gen\src\classes\texture2d_array_rd.cpp ...
Compiling <godot-cpp>\gen\src\classes\resource_importer_texture_atlas.cpp ...
Compiling <godot-cpp>\gen\src\classes\rd_shader_source.cpp ...
Compiling <godot-cpp>\gen\src\classes\resource_saver.cpp ...
Compiling <godot-cpp>\gen\src\classes\gpu_particles_collision_sdf3d.cpp ...
Linking Static Library <godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  <godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,<作業場所>\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```
