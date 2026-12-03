# Issue #376　範囲技の発動と命中の粒子

## 1. まとめ

| 仕様 | 対応 |
| --- | --- |
| 作者の設定 | 「技を作る」で発動と命中の粒子を個別に選び、値を作品へ保存する |
| 発動 | 戦闘が発動を確定した術者と固定中心を使い、対象がいないときも地表に表示する |
| 命中 | 実際に当たった相手の足元に表示する |
| 発動の種類 | 地面に残る技の円と地図効果を範囲技の発動から除く |
| 旧ライブラリ | 術者つきの発動通知に対応しているかを調べる。旧版では命中粒子を表示し、発動粒子には再ビルドが必要と知らせる |

## 2. 変更したファイル

| ファイル | 内容 |
| --- | --- |
| `native/core/battle_core.h/.cpp` | 既存の確定円に範囲技の術者IDを加える |
| `native/godot/battle_native.h/.cpp` | `get_area_burst_pulses()` で術者・中心X・中心Y・半径を取り出す |
| `bin/libbattle.windows.x86_64.dll` | 公式手順で再ビルドしたWindows戦闘用DLL |
| `scripts/combat_skill.gd`、`scripts/strategy/combat_skill_editor.gd` | 範囲技で選んだ粒子の保存、検査、編集 |
| `scripts/battle_view.gd`、`scripts/battle_skill_particles.gd` | 発動と実命中の粒子を別々に読み、適切な座標で描く |
| `tests/editor_area_burst_particle_presets.gd` | 新旧の通知、作者画面、通常戦闘、別環境を確認 |

景観用の `get_area_impacts()` は従来の中心X・中心Y・半径・景観物へのダメージを返す。範囲技と床の判定の順番を保った。

## 3. 確認結果

| 確認 | 成功 | 失敗 |
| --- | ---: | ---: |
| 変更前の術者つき通知の再現 | 6 | 1（通知なし） |
| 新DLLでの術者つき通知 | 12 | 0 |
| 専用試験。編集画面、持ち運び、通常戦闘1920×1080 | 32 | 0 |
| 旧DLLの命中表示と警告 | 9 | 0 |
| 既存の範囲技と反復 | 20 + 12 | 0 |
| 既存の景観物への範囲効果と地面技 | 9 + 11 | 0 |
| 既存の範囲技の画面表示 | 6 | 0 |
| 既存の粒子の寿命、地面技の粒子、槍の粒子 | 17 + 21 + 21 | 0 |
| 範囲検査（基点 `c7b13b2`） | 11ファイル | 0 |

同じ刻み・同じ中心の発動2件を術者ごとに区別し、地面に残る技と地図効果を除いた。最初と最後の実発動、空発動、倒れた術者、地図切替を試験した。設定を外した対照戦闘とは毎刻みのHP・命中・勝敗・照合値が一致した。

通常戦闘の画像では、固定中心の橙色と移動した相手の足元の紫色を重ならない枠で確認した。カメラ移動・拡大後も各座標に追従した。作品と地図を持ち運び用に書き出して別フォルダーへ移し、元の地図とユーザープリセットを外してから新しいユーザーデータで再生した。

### 照合値

| 試験 | 照合値 | 結果 |
| --- | --- | --- |
| `check_determinism` | `cb28a9fe94cc8b20` | 一致 |
| `check_switch` | `cff916ab0a8e1e91` | 一致 |
| `check_strategy` | `dcedb91280542acf` | 一致 |
| `check_climb` | `13ab8986ad71cb77` | 15/0、一致 |
| `check_effects` | `82ce807572a4cf71` | 22/0、一致 |
| `check_terrain_effects` | `e98d8714e5bed192` | 16/0、一致 |
| `check_move_types` | `e451754a4e21329a` | 20/0、一致 |

照合7本はC++の変更後に実行した。その後で既定ブランチと合流し、作者画面と粒子表示を追加した。合流から最終試験までDLLのSHA-256は一致した。

## 4. 画面で確かめる手順

1. 「技を作る…」から「範囲技を追加」を押し、発動と命中の粒子を選ぶ。
2. 技を人材に割り当て、保存して通常戦闘を始める。
3. 円の中心と、実際に当たった相手の足元でそれぞれ粒子が出るのを確認する。

## 5. 作業場所・基点

- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-motion-mesh-topology-240-dec03`
- 起点 `8da53df08b338ef5760380bc5e6698e324fd2d9e`。寿命曲線の対応と発光の更新を含む `c7b13b2437b562681bb4ce49debdc0af5724dbff` を合流。
- ネイティブ差分 `ab40c92ed24f6d0e474aebdcbcfd7b401340ce86`。
- 作者画面と通常戦闘の描画の差分 `85ec10de7f99d0216013ff9f1bbce3c8689f369a`。
- Windows以外で術者つきの発動通知を利用する場合は、戦闘用ライブラリをソースから再ビルドする。

## 6. Windows DLL のビルド

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。#362 が使ったディレクトリーで既存のライブラリとキャッシュを再利用した。

```powershell
scons platform=windows target=template_release use_mingw=yes
```

| 対象 | SHA-256 |
| --- | --- |
| 旧DLL | `a643001511183ceb692b5a58b93568bb93372bec34e6e00455db5147d1d204bb` |
| 新DLL | `4002aa0da3c85bc09d4ed5744cf429a84305c90dfd27952c6fc28f91d20a03b9` |

ビルドの終了コードは0。以下は末尾のログ。リンクコマンドの絶対パスを作業場とSDKに置き換えた。

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: `<SDK>\bin\libgodot-cpp.windows.template_release.x86_64.a' is up to date.
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o <作業場>\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o <SDK>\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,<作業場>\bin\liblibbattle.windows.x86_64.a
scons: done building targets.
```
