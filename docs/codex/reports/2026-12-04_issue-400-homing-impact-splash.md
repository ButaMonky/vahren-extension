# #400 追尾弾が着弾した場所の周囲にも当たる

[Issue #400](https://github.com/ButaMonky/vahren-extension/issues/400)
基点 `15de24c30939e27c3de45cf3fd1f4ae5ea334ff7`
作業場 `C:/Users/Saito/AppData/Local/Temp/vahren-skill-homing-splash-400-dec04`

## まとめ

追尾弾の「着弾で周囲にも当たる」で、半径0.05〜8マスと威力1〜200%を指定できる。下見に円が出て、保存・再開後に人材が使う技にも同じ設定が届く。半径1.25マス、威力60%の見本を制作し、通常戦闘で直撃、周囲への追加ダメージ、円、直撃の粒子を確認した。

- 円の中心は相手に実際に弾が当たった時点の相手の位置。体が円に触れる生きた敵に、1発の実命中につき1回ずつ作用する。直撃の相手と味方を除く。
- 威力は基準攻撃力に対する割合。追加ダメージにも通常の防御・高低差とダメージのばらつきを適用する。命中に設定した状態異常や追尾弾の命中粒子は直撃でだけ発生する。
- 既存の範囲効果と同様に景観物へ通知する。追尾弾の追加円は専用の通知を使うため、設置技の円と混ざらない。着弾できなかった弾と、発射前に中断した弾は効果を出さない。
- 今回は初期値が無効の追尾弾に付ける。技をIDでつなぐ機能や命中からの遅延は次の検討対象。旧DLLの試遊では通常の追尾弾が使われ、制作画面に案内が出る。

## 変更

| ファイル | 内容 |
| --- | --- |
| `scripts/combat_skill.gd`・`scripts/strategy/combat_skill_editor.gd` | 任意の `impact_splash` の保存検査、半径・威力の入力、着弾の下見 |
| `scripts/battle_sim.gd`・`scripts/battle_view.gd`・`scripts/battle_skill_particles.gd` | 対応ライブラリでだけ追加円と景観ダメージを読み、直撃の粒子を一度表示 |
| `native/core/battle_core.{h,cpp}`・`native/godot/battle_native.{h,cpp}` | 実命中時の周囲判定、追尾弾と他の範囲効果の通知の区別。既存の区画検索を使い、対象の番号順に処理 |
| `bin/libbattle.windows.x86_64.dll` | Windowsの配布用ライブラリ |
| `tests/check_homing_impact_splash.gd`・`tests/editor_homing_impact_splash.gd` | 戦闘計算と制作・保存・再開・実戦の確認 |

`BattleNative.get_homing_impact_splashes()` はその刻みの追尾弾の追加円のみを `[x, y, radius, damage]` の繰り返しで返す。景観物は従来の `get_area_impacts()` で範囲効果全体を受け取る。

## 試験

最初の計算試験を修正前のDLLで実行し、通常の直撃が起きても着弾円と近くの敵への追加ダメージが出ない失敗4件を再現した。最終版では相手の移動後の位置、設置技の別通知も試験した。制作と戦闘の記録はWindowsの1920×1080画面で2枚撮影した。

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 着弾の追加効果の計算 | 27 | 0 | |
| 着弾の追加効果の制作と通常戦闘（1920×1080） | 22 | 0 | |
| 既存の追尾弾の計算と制作 | 18＋15 | 0 | |
| 既存の範囲技、設置技、飛び道具の粒子 | 20＋11＋35 | 0 | |
| `check_determinism` | 合格 | 0 | `cb28a9fe94cc8b20` |
| `check_switch` | 合格 | 0 | `cff916ab0a8e1e91` |
| `check_strategy` | 合格 | 0 | `dcedb91280542acf` |
| `check_climb` | 15 | 0 | `13ab8986ad71cb77` |
| `check_effects` | 22 | 0 | `82ce807572a4cf71` |
| `check_terrain_effects` | 16 | 0 | `e98d8714e5bed192` |
| `check_move_types` | 20 | 0 | `e451754a4e21329a` |

Godot 4.7.2。公式ランナーで14本を実行し、最後の変更を同じ試験用コピーへ反映して14本を再確認した。最終設定の再確認では各試験の終了コード0と元の出力を確認。補助スクリプトの結果照合で正規表現の空白処理を訂正した。実行対象の変更12ファイルのSHA-256は候補と一致。範囲検査は報告書を含めてOK 13件、NG 0件。

## 画面で確かめる手順

1. 戦略マップエディターの「技を作る…」で「追尾弾を追加」を押す。
2. 「着弾で周囲にも当たる」を入れ、たとえば半径1.25マス・威力60%にする。
3. 下見のつまみを発射時点から命中後まで動かして円を確認し、人材に割り当てて保存する。
4. 開き直して試遊から出撃する。敵が近くにいる場所への直撃で一度だけ円が出る。味方や円外の相手は無傷。

## Windowsビルド

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。#392と同じキャッシュを使い、公式コマンドで `fef2270` を組み立てた。

```powershell
scons platform=windows target=template_release use_mingw=yes
```

終了コード0。DLL SHA-256 `f92d7ac19e69bf6c68b87112372f754674d2229549c634d425068e7d60b7d5a6`。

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
g++ … -shared -o <作業場>\bin\libbattle.windows.x86_64.dll … <SDK>\bin\libgodot-cpp.windows.template_release.x86_64.a …
scons: done building targets.
```

## コミット

- `8372051` 追尾弾の実命中で周囲に追加効果を出す
- `fef2270` 追尾弾の追加円と設置技の通知を分ける
- 技エディターとWindows DLL、実戦試験と報告を後続コミットに収録。
