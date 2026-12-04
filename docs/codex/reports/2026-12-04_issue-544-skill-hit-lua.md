# 作業報告 #544 追尾弾の命中時にLuaで状態を付ける

- 担当 Codex、2026-12-04
- 開始 `8ff99549683e959256b490c6c4f36721dfde15fa`（#543 取り込み後）
- 作業枝 `codex/skill-hit-lua`
- 作業場所 `C:/Users/Saito/.codex/worktrees/skill-hit-lua/vahren-harbor-field-and-siege-dec04`
- [Issue #544](https://github.com/ButaMonky/vahren-extension/issues/544)（#53 の最初の一経路）

## 1. まとめ

「効果を作る」で用意した状態を、追尾弾の「命中時のLua」から効果IDで選べるようにしました。本文を保存する前に、ダメージと戦闘の刻みを入れて結果を試せます。通常戦闘では、敵に直接命中し、Luaが正常に終わったときだけ既存の状態処理へ渡します。

| 項目 | 確認 |
| --- | --- |
| Luaで条件と効果IDを指定 | `hit_damage()`、`battle_tick()`、`apply_status(id)`。試すだけでは作品・戦闘を変更しない |
| 固定状態との併用 | Luaを使う間は固定設定を休止。値は作品に残り、Luaを空にして保存すると復帰 |
| 命中と効果 | 敵への実命中で一つだけ要求。空振り・飛沫・設置技の命中には使わず、状態の耐性を適用 |
| 再開 | 弾が飛んでいる刻みをF5保存し、作品を移して通常ロード。再開後の実命中で選んだ状態が一重付く |
| 実行の制限 | 命令数とメモリを制限。エラーの出る本文は途中の要求も破棄。本文を戦闘中に一度組み立て、命中時は関数を呼ぶ |

## 2. 変更ファイル

| ファイル | 内容 |
| --- | --- |
| `prototypes/09_strategy/scripts/combat_skill.gd` | 追尾弾の任意Luaと固定状態の優先規則 |
| `prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd` | 本文・試す入力と結果の窓、固定状態の表示 |
| `prototypes/09_strategy/scripts/strategy/scenario_authoring.gd` | 作品の保存・読込でLuaの構文を確認 |
| `prototypes/09_strategy/scripts/battle_sim.gd` | 既存の実命中と状態付与を接続。途中セーブの初期照合に使う本文を区別 |
| `prototypes/09_strategy/scripts/skill_hit_lua.gd` | 命中専用のLua環境と結果の検査 |
| `prototypes/09_strategy/tests/check_skill_hit_lua.gd` | モデル、Luaの制限と戦闘回帰 |
| `prototypes/09_strategy/tests/editor_skill_hit_lua.gd` | 効果・Luaの制作、保存、通常出撃、移設してF5から再開 |
| この報告書 | 試験結果と操作手順 |

ゲーム側にはLuaの関数3つだけを追加しました。C++・DLL・効果を作る既存画面・地形Luaに変更はありません。

## 3. 試験

Godot 4.7.2、Windows。一時プロファイルを使用。画面試験は1920×1080で「試す」を表示位置から左クリックし、保存と試すボタンが画面に収まることを検査。撮影 `%TEMP%/vahren-544-window-click/hit-lua-editor.png`。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 専用モデル・Lua・実弾 `check_skill_hit_lua`（旧モデル先行） | 1 | 4 |
| 専用モデル・Lua・実弾 `check_skill_hit_lua`（新版） | 39 | 0 |
| 専用制作画面・通常出撃・移設再開 `editor_skill_hit_lua` | 31 | 0 |
| 既存 `check_scenario_effect_binding` | 10 | 0 |
| 既存 `check_scenario_effect_defs` | 13 | 0 |
| 既存 `check_skill_impact_followup_battle` | 25 | 0 |

#545 取り込み済みの本線 `7cf9463eebf1445476888b4e1bd9406410dce278` と製品コミット `1d4f2135461a90c6a5b7466ee3bb95715ec0c830` の統合候補（`9207fe440a38fe78eba42527237b2f1e407954bb`）で、公式 `tools/run_tests.ps1` の照合7本・関連4本を実行しました。製品コードにはその後変更を加えていません。

| 照合 | 値 | 結果 |
| --- | --- | --- |
| `check_determinism` | `cb28a9fe94cc8b20` | 一致 |
| `check_switch` | `cff916ab0a8e1e91` | 一致 |
| `check_strategy` | `dcedb91280542acf` | 一致 |
| `check_climb` | `13ab8986ad71cb77` | 一致 |
| `check_effects` | `82ce807572a4cf71` | 一致 |
| `check_terrain_effects` | `e98d8714e5bed192` | 一致 |
| `check_move_types` | `e451754a4e21329a` | 一致 |

範囲検査は OK 8 件、NG 0 件。公開枝と #545 の統合候補に競合なし。

## 4. 手で確かめる

1. 戦略地図の「効果を作る」で、正の持続時間を持つ効果を作ってIDを確認する。
2. 「技を作る」で追尾弾を選び、「命中時のLua」を開いて下の例の効果IDを置き換える。
3. 試しのダメージを 8 と 12 に切り替えて「試す」を押し、下の結果を確認して保存する。
4. 追尾弾を人材に割り当てて試遊し、敵に当たると状態が付くことを確かめる。

```lua
if hit_damage() >= 12 then
    apply_status("meadow_chill")
end
```

## 5. 残りと判断

- Luaから指定する効果IDは実行時に確かめます。Lua本文中の動的な参照は、効果の削除時に静的に追跡しません。
- 今回のLua呼び出しは追尾弾の直接命中が対象。他の技、状態そのものの周期Lua、Linux実機の試験は後続です。

## 6. コミット

- `1d4f213` 追尾弾の実命中でLuaから状態効果を指定する
