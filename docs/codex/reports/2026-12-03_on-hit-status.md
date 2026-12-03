# 命中で毒や冷えを付ける技

## 1. まとめ

戦略の「技を作る…」で、槍突き・追尾弾・貫通弾・範囲技に「毒」か「冷え」を付けられる。成功した命中で相手が生き残り、耐性が許す場合に、今ある状態を1回付ける。

![追尾弾に毒を付ける画面](images/on-hit-status-editor.png)

| 項目 | 結果 |
| --- | --- |
| 制作 | 命中で付く状態から「なし」「毒」「冷え」を選ぶ。技を人材に割り当てて保存し、開き直す |
| とどく条件 | 実際に当たった生存中の敵。貫通弾は触れた敵ごと、連続範囲技は発動ごとに判定する |
| 耐性と持続 | 既存の毒の重なりと冷えの持続時間を使う。耐性で効き方が変わる |
| 従来の戦闘 | 状態の指定を省くとこれまでの攻撃。従来の照合値7本は比較の参考として記録 |

## 2. 変更したファイル

- `combat_skill.gd` と `strategy/combat_skill_editor.gd` に技の状態設定、保存時の確認、編集欄を追加。
- `battle_sim.gd` は出撃時、作品に保存された状態のIDを登録済みの効果番号に変える。
- `native/core/battle_core.cpp`、`battle_core.h`、`native/godot/battle_native.cpp`、`battle_native.h` に `set_unit_type_on_hit_effect(type, effect_index)` を追加。Windows用DLLを更新。
- `check_on_hit_status.gd` と `editor_on_hit_skill.gd` で命中、耐性、複数の開始条件、制作と通常戦闘を確認。

## 3. 試験

| 試験 | 成功 | 失敗 | 照合値 |
| --- | ---: | ---: | --- |
| 命中による状態の計算 | 12 | 0 | |
| 状態の制作、保存・通常戦闘 | 13 | 0 | |
| 回復の計算 | 11 | 0 | |
| 貫通弾の計算 | 13 | 0 | |
| 決定性 | 合格 | 0 | `cb28a9fe94cc8b20` |
| 地図切り替え | 合格 | 0 | `cff916ab0a8e1e91` |
| 戦略 | 合格 | 0 | `dcedb91280542acf` |
| 階段 | 15 | 0 | `13ab8986ad71cb77` |
| 効果 | 22 | 0 | `82ce807572a4cf71` |
| 地形の効果 | 16 | 0 | `e98d8714e5bed192` |
| 動き方 | 20 | 0 | `e451754a4e21329a` |

初回の試験コピーでは、戦闘の機能チェックの変数に明示的な型が無いため読み込みに失敗した。型を指定して読み込みからやり直した。通常戦闘に渡す試験データには種が必要だったので、新しく取得した種を渡し、表示の試験だけ再実行した。

## 4. 検証方針

- 通常プレイでは、同じ状況から異なる展開になることを許容する。今回の新しい試験では、異なる種でも実際に命中した敵だけが状態を受けることを確かめる。
- 固定の種はバグの再現と変更の比較に使う。勝敗や次の展開が変わっても、実際の結果が章分岐・保存・再開に正しく反映されることを確かめる。

## 5. 画面で確かめる

1. 「技を作る…」から追尾弾、貫通弾、槍突き、範囲技を選ぶ。
2. 「命中で付く状態」で毒または冷えを選び、人材に割り当てる。
3. 作品を開き直して設定を確認し、その人材を通常戦闘に出す。

作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-on-hit-status-dec03`。作業元は `73d2c82`、統合試験時点は `3a1809e`。

## 6. Windows用DLLの組み立て

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（`27d9dd2`）。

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
g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static -static-libgcc -static-libstdc++ -shared -o <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll core\audio_engine.o core\battle_core.o core\layer_core.o core\paint_core.o core\terrain_mesh.o core\ma_impl.o godot\audio_native.o godot\auto_placement_native.o godot\battle_native.o godot\layer_native.o godot\paint_native.o godot\register_types.o godot\sprite_batch.o godot\terrain_native.o  <godot-cpp>\bin\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,<作業場所>\prototypes\09_strategy\bin\liblibbattle.windows.x86_64.a Linking Shared Library <作業場所>\prototypes\09_strategy\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
```

## 7. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_on-hit-status.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/on-hit-status-editor.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/bin/libbattle.windows.x86_64.dll（許可：prototypes/09_strategy/bin/libbattle.windows.x86_64.dll）
OK  prototypes/09_strategy/native/core/battle_core.cpp（許可：prototypes/09_strategy/native/core/battle_core.cpp）
OK  prototypes/09_strategy/native/core/battle_core.h（許可：prototypes/09_strategy/native/core/battle_core.h）
OK  prototypes/09_strategy/native/godot/battle_native.cpp（許可：prototypes/09_strategy/native/godot/battle_native.cpp）
OK  prototypes/09_strategy/native/godot/battle_native.h（許可：prototypes/09_strategy/native/godot/battle_native.h）
OK  prototypes/09_strategy/scripts/battle_sim.gd（許可：prototypes/09_strategy/scripts/battle_sim.gd）
OK  prototypes/09_strategy/scripts/combat_skill.gd（許可：prototypes/09_strategy/scripts/combat_skill.gd）
OK  prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd（許可：prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd）
OK  prototypes/09_strategy/tests/check_on_hit_status.gd（許可：prototypes/09_strategy/tests/check_on_hit_status.gd）
OK  prototypes/09_strategy/tests/editor_on_hit_skill.gd（許可：prototypes/09_strategy/tests/editor_on_hit_skill.gd）
結果：OK 12 件、NG 0 件
```
