# 作業報告 #552 槍突きの実命中でLuaから状態を付ける

- 担当 Codex、2026-12-04
- 開始 `b267b4b172f81c98b0525a461aa17f0de76a2eb3`（#550 取り込み後の `origin/prototypes-02-09`）
- 作業枝 `codex/strike-hit-lua`
- 作業場所 `C:/Users/Saito/.codex/worktrees/strike-hit-lua/vahren-harbor-field-and-siege-dec04`
- [Issue #552 の作業範囲](https://github.com/ButaMonky/vahren-extension/issues/552)

## 1. まとめ

槍突きの作者画面で「命中時のLua」を選び、追尾弾と同じ `hit_damage()`、`battle_tick()`、`apply_status(id)` を使えます。固定した先に槍が実際に当たったときだけ、Luaが要求した状態を既存の耐性・持続時間の処理に渡します。踏み込みでも同じ動きです。

| 項目 | 結果 |
| --- | --- |
| 作者のLua | ダメージと刻みを入れて下見し、保存後に人材に割り当てる |
| 命中と空振り | 構え・相手の回避・通常近接では状態を付けない。固定点・踏み込みで実命中すると一重付く |
| 既存作品 | Luaを空にすれば従来の固定状態を使う。追尾弾や派生攻撃の規則も維持 |
| 途中保存 | 通常出撃で構えた刻みをF5保存。作品を移して通常ロードし、再開後の実命中で一重付いた |

## 2. 変更ファイル

| ファイル | 内容 |
| --- | --- |
| `prototypes/09_strategy/scripts/combat_skill.gd` | `supports_hit_lua(kind)` で制作と保存の対応を共有 |
| `prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd` | 既存の命中Lua画面を槍からも開く |
| `prototypes/09_strategy/scripts/battle_sim.gd` | 対応する槍の型と既存の近接命中を結び付ける。追尾弾と派生成分を区別 |
| `prototypes/09_strategy/tests/check_strike_hit_lua.gd` | 近接の回避、踏み込み、固定効果、普通の近接との違いを実際の戦闘で確認 |
| `prototypes/09_strategy/tests/editor_strike_hit_lua.gd` | 作品の編集・保存から通常出撃、F5、移設・再開後の実命中まで確認 |
| この報告書 | 試験結果と操作 |

C++・DLL、Luaの関数、セーブの形式の変更はありません。

## 3. 試験

Godot 4.7.2、Windows。画面試験は1920×1080で表示した「試す」を左クリックし、作品を開き直して通常試遊。画面は `%TEMP%/vahren-552-window/strike-hit-lua-editor.png`。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 専用計算 `check_strike_hit_lua`（旧版） | 2 | 7 |
| 専用計算 `check_strike_hit_lua`（新版） | 9 | 0 |
| 専用制作・通常出撃・移設再開 `editor_strike_hit_lua`、画面なし | 24 | 0 |
| 専用制作・通常出撃・移設再開 `editor_strike_hit_lua`、実画面 | 25 | 0 |
| 既存追尾弾のLua `check_skill_hit_lua` | 39 | 0 |
| 既存追尾弾の制作・途中再開 `editor_skill_hit_lua`、画面なし | 30 | 0 |
| 既存固定点の槍 `check_fixed_strike` | 11 | 0 |
| 既存踏み込みの槍 `check_lunge_strike` | 28 | 0 |
| 既存状態の登録 `check_scenario_effect_binding` | 10 | 0 |

旧版では槍のLuaを保存できず、Lua付きの槍は構え・固定点命中の想定を満たさなかった。照合と既存の計算試験は `tools/run_tests.ps1` で実行。記録は `%TEMP%/vahren-552-golden-official/results.csv`。

| 照合 | 値 | 結果 |
| --- | --- | --- |
| `check_determinism` | `cb28a9fe94cc8b20` | 一致 |
| `check_switch` | `cff916ab0a8e1e91` | 一致 |
| `check_strategy` | `dcedb91280542acf` | 一致 |
| `check_climb` | `13ab8986ad71cb77` | 一致 |
| `check_effects` | `82ce807572a4cf71` | 一致 |
| `check_terrain_effects` | `e98d8714e5bed192` | 一致 |
| `check_move_types` | `e451754a4e21329a` | 一致 |

範囲検査 OK 6 件、NG 0 件。

## 4. 操作手順

1. 「技を作る」で槍突きを選び、「命中時のLua」を開く。
2. `if hit_damage() >= 12 then apply_status("poison") end` などを入力し、ダメージ値を変えて「試す」。
3. 保存して人材に割り当て、通常の戦闘で槍が当たったときに状態が付くことを確かめる。

## 5. 判断と残り

- 槍の型に届く既存の近接命中通知を使いました。構えの時刻や描画を命中判定に使いません。
- 固定点の槍を扱えない旧バイナリではLuaを通常近接へ代用しません。Linux実機は未確認です。

## 6. コミット

- `ddc6fef` 槍突きの実命中でも作者のLuaから状態効果を指定する
