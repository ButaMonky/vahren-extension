# TASK-005c：効果・地形のデータを読み込んで、戦闘の効果の計算につなぐ

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-01 の 1 番目**（`docs/codex/tasks/BATCH-01.md` の決まりに従う）
- 元のブランチ：`prototypes-02-09`（`git log --oneline -5` に `607dee3` があること）
- 作業ブランチ：`codex/TASK-005c-effects-data`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-005c.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`tests/check_effect_data.gd`・`tests/check_terrain_effects.gd`（どちらも `prototypes/09_strategy/` の中）
- 設計の元：Claude Docs「D-01 地形と効果のデータの形（案）」

---

## 0. 何のための作業か
TASK-005a で、C++ に効果の計算（重なり・時間・耐性・印）ができました。この作業では、それを**実際のデータとつなぎます**：
- `data/effects.json` を v2 の形（重なり方・時間・数値つき）にし、戦闘の開始時に C++ に登録する。
- 地形（`terrains.json`。今の v1 のまま読めるようにする）の効果と印、効果範囲の効果、兵種の耐性（`resist`）と「印の地形にいる間だけの効果」（`on_tags`）を登録する。
- Codex が前に作った地形の小さな言語（`terrain_program.gd`・`terrain_scripts`）をやめ、地図ごとの上書き（`terrain_overrides`）にする。
これで、毒沼で毒が重なる・足止めで遅くなる・聖域で聖女が回復する、が実際の戦闘で起きるようになります。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/data/effects.json
allow: prototypes/09_strategy/scripts/effect_data.gd
allow: prototypes/09_strategy/scripts/battle_map.gd
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/data_loader.gd
allow: prototypes/09_strategy/scripts/gimmick_runner.gd
allow: prototypes/09_strategy/scripts/structures.gd
allow: prototypes/09_strategy/scripts/main.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_battle.gd
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/tool_terrain.gd
allow: prototypes/09_strategy/scripts/terrain_program.gd
allow: prototypes/09_strategy/scripts/terrain_program.gd.uid
allow: prototypes/09_strategy/tests/editor_authoring.gd
deny: prototypes/09_strategy/tests/check_effect_data.gd
deny: prototypes/09_strategy/tests/check_terrain_effects.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

（`terrain_program.gd` と `.uid` は「消す」ために許可しています。`editor_authoring.gd` は、Claude が書き直した差分を当てるために許可しています。）

## 2. 変えること
この仕様書と同じフォルダの **`TASK-005c.diff`** に、Claude が作業用の環境で試した差分があります。
`git apply docs/codex/tasks/TASK-005c.diff` で当ててください（`terrain_program.gd` を消す変更も入っています）。当てたら、下の一覧と見比べて全部入っていることを確かめ、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/effect_data.gd`（新規） | 効果・地形のデータを v2 にそろえる static 関数：`effects_v2`・`terrains_v2`・`normalize_applies`・`finish_terrain`・`apply_overrides`・`overrides_from_scripts` |
| `data/effects.json` | v2 の形（`format`・`version`・`effects`）にし、8 個の効果に仮の数値を入れる |
| `scripts/data_loader.gd` | `terrains` と `effects` を `EffectData` でそろえてから返す |
| `scripts/battle_map.gd` | `terrain_scripts` をやめて `terrain_overrides`。古い `terrain_scripts` は読み込み時に上書きへ直す。効果範囲の `stacks` を読み書きする |
| `scripts/battle_sim.gd` | `setup()` の最後の引数に `p_effects`。`_setup_effects()`・`_register_kinds()`・`cell_kind()`・`update_cell_kinds()` を足し、効果・耐性・印・地形の種類・兵種の耐性と印の効果を C++ に登録。効果範囲の効果も登録。`terrain_program` を使っていた所を全部消す |
| `scripts/gimmick_runner.gd`・`scripts/structures.gd` | `set_cells` の後に `sim.update_cell_kinds(cells)`。`terrain_program` の行を消す |
| `scripts/battle_view.gd` | 「毒 n」の表示（`terrain_program` を使う所）を消す |
| `scripts/main.gd`・`scripts/strategy/strategy_battle.gd` | `sim.setup(...)` に `data["effects"]` を渡す |
| `scripts/editor/editor_main.gd` | 地形・効果を `EffectData` でそろえて読む。地点などの記録の `terrain_scripts` を `terrain_overrides` にする |
| `scripts/editor/tool_terrain.gd` | 「選択地形のスクリプト…」ボタンと、その画面（`_edit_script`・`_try_script`）を消す（上書きを編集する画面は TASK-008 で作る） |
| `scripts/terrain_program.gd`・`.uid` | 消す |
| `tests/editor_authoring.gd` | 小さな言語を使っていた確認を、`terrain_overrides` と効果の確認に書き直す（Claude が書いた） |

決まり（差分の中身の説明。Codex が自分で変えないこと）：
- C++ の番号は、効果は**名前の文字の順**、耐性の名前も文字の順、印の名前も文字の順（32 個まで）、地形の種類も地形の名前の文字の順で登録する（辞書の並び順に頼らない）。
- 足場の物の上のマスは、地形の効果がかからない（地形の種類 -1）。今の決まりと同じ。
- `setup()` に効果を渡さなければ、今までどおり効果の計算はしない（今の試験の照合値が変わらないようにするため）。

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面なし（`--headless`）：
1. `res://tests/check_effect_data.gd` → `データの試験：成功 31、失敗 0`
2. `res://tests/check_terrain_effects.gd` → `地形の効果の試験：成功 16、失敗 0`。`地形の効果の照合値：` の行も貼る（Claude は `tick=116 winner=0 hash=e98d8714e5bed192`）。
3. 今までの照合値が変わらない：`check_effects`（`82ce807572a4cf71`）・`check_climb`（`13ab8986ad71cb77`）・`check_determinism`（`cb28a9fe94cc8b20`）・`check_switch`（`cff916ab0a8e1e91`）・`check_strategy`（`dcedb91280542acf`）・`check_structures`・`check_history`

画面あり：
4. `editor_authoring.gd`（`成功 34、失敗 0`）・`editor_history.gd`・`editor_check.gd`・`editor_objects.gd`・`editor_gimmick.gd`・`editor_marks.gd`・`editor_codex_01.gd`・`editor_fort.gd`・`check_terrain_library.gd` を1回ずつ動かし、最後の行を貼る。
5. 手で確かめる：`遊ぶ_嵐の谷.bat` で戦闘を1回見て、エラーが出ないこと。マップエディターの地形の道具に「選択地形のスクリプト…」が無いこと。

最後に：
6. `python tools/check_scope.py --spec docs/codex/tasks/TASK-005c_effects-data.md --base origin/prototypes-02-09` → NG 0 件。
7. `git status` がきれい（Godot が作る `.uid` は足さない）。

## 4. やってはいけないこと
- 合格の試験 2 本を変える。差分に入っていない変更をする。
- `data/terrains.json`・`data/units.json` を変える（印や耐性のデータは後の作業で入れる）。
- C++（`native/`・`bin/`）を変える。
