# TASK-005b：動き方の種類（水上歩行・騎馬など）を作者がデータで足せるようにする（C++）

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-01 の 2 番目**（`docs/codex/tasks/BATCH-01.md` の決まりに従う）
- 元のブランチ：**TASK-005c の作業ブランチ `codex/TASK-005c-effects-data`**（BATCH-01 の決まり。005c を取り込んだ後なら `prototypes-02-09`）
- 作業ブランチ：`codex/TASK-005b-move-types`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-005b.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/check_move_types.gd`
- **C++ を変えてよいタスク**です。`AGENTS.md` 7 章を必ず読んでから始めてください。
- 設計の元：Claude Docs「D-01 地形と効果のデータの形（案）」の 3 章（決定：地形は重さと印だけ。動き方ごとの違いは動き方の側に書く）

---

## 0. 何のための作業か
今の動き方は「歩き」と「飛行」の 2 つだけです。この作業で、`data/move_types.json` に動き方を足せるようにします。
動き方は、地形の**印（タグ）**ごとに「入れるか」「道を選ぶときの重さの倍率」「速さの倍率」と、「登れる段差」を持ちます。
例：水上歩行は「水」の地形に入れて速さ 2 倍。騎馬は段差 4 までしか登れず、「沼」に入れない。兵種の `move` に名前を書くと、その動き方になります。

- `foot`（歩き）と `fly`（飛行）は今まで通りの特別なもの（C++ の番号 0 と 1）。
- それ以外の動き方は、名前の文字の順に C++ の番号 2, 3, … を付ける（最大 40 個。#1940 で 6 から増やした）。番号ごとに「入れるか・重さ・速さ」のマスの表と、道探しの下ごしらえ・区域番号を持つ。
- #1940 で足した欄：
  - `terrains`：地形の id ごとの「入れるか・重さの倍率・速さの倍率」。印（tags）の後に掛ける。
  - `even`：true なら地形の重さ（move_cost）で遅くしない。どの地形も重さ 10・速さ 1 から始め、tags・terrains だけを掛ける。
    歩く速さは「10 ÷ 重さ × 速さの倍率」なので、重さの倍率を変えたときは速さの倍率で合わせる。
  - 戦場（stage）の `move_types` は、作品の動き方に足して使う（同じ名前は戦場の物）。
- 動き方を渡さなければ、今までどおり（照合値は変わらない）。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_core.cpp
allow: prototypes/09_strategy/native/godot/battle_native.h
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/data/move_types.json
allow: prototypes/09_strategy/data/terrains.json
allow: prototypes/09_strategy/scripts/effect_data.gd
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/data_loader.gd
allow: prototypes/09_strategy/scripts/main.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_battle.gd
deny: prototypes/09_strategy/tests/check_move_types.gd
deny: prototypes/09_strategy/bin/libbattle.linux.x86_64.so
deny: prototypes/09_strategy/native/third_party/**
```

## 2. 変えること
同じフォルダの **`TASK-005b.diff`** を `git apply docs/codex/tasks/TASK-005b.diff` で当ててください（TASK-005c を当てた後の状態に当たる差分です）。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `battle_core.h/.cpp` | `MoveLayer`（追加した動き方のマスの表・道探しの下ごしらえ・区域番号）。`UnitType`・`Unit` に `mt`（動き方の番号）。`ok`・`can_step`・`build_edges`・`nearest_open` を「飛ぶか」ではなく「動き方の番号」で動くようにする。`find_path_mt`・`walkable`・`region_in`・`build_regions_mt`・`set_move_layer`・`set_layer_cells`・`set_unit_type_move`・`regions_of`。`move_to` で追加した動き方の重さと速さを使う。`set_cells`・`switch_map` で追加した動き方も作り直す |
| `battle_native.h/.cpp` | `set_move_layer`・`set_layer_cells`・`set_unit_type_move` を足す。`get_regions(mt = 0)` で動き方ごとの区域番号を返す |
| `data/move_types.json`（新規） | foot・fly・aquatic（水上歩行）・horse（騎馬）の 4 つ |
| `data/terrains.json` | 9 個の地形に `tags`（水・浅瀬・沼・林・雪・砂・火・岩）を足す |
| `scripts/effect_data.gd` | `move_types()` を足す |
| `scripts/battle_sim.gd` | `setup()` の最後の引数に `p_move_types`。`_setup_moves`・`_send_layers`・`move_cell` を足し、`update_cell_kinds` と `switch_map` で追加した動き方も更新する |
| `scripts/data_loader.gd`・`main.gd`・`strategy_battle.gd` | `move_types` を読み、`setup()` に渡す |

決まり（差分の中身の説明。Codex が自分で変えないこと）：番号 0（歩き）と 1（飛行）の計算は、今までと全く同じにする（照合値を変えないため）。マスの表は GDScript（`move_cell`）が作って C++ に渡す。足場の物の上は、どの動き方でも普通に歩ける。

## 3. 組み立て
`prototypes/09_strategy/native` で `scons platform=windows target=template_release use_mingw=yes`。

## 4. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面なし（`--headless`）：
1. `res://tests/check_move_types.gd` → `動き方の試験：成功 20、失敗 0`。`0.5 秒で進んだ距離：` と `動き方の照合値：` の行も貼る（Claude は `tick=300 winner=-1 hash=e451754a4e21329a`）。
2. 今までの照合値が変わらない：`check_effects`（`82ce807572a4cf71`）・`check_climb`（`13ab8986ad71cb77`）・`check_terrain_effects`（`e98d8714e5bed192`）・`check_effect_data`（成功 31）・`check_determinism`（`cb28a9fe94cc8b20`）・`check_switch`（`cff916ab0a8e1e91`）・`check_strategy`（`dcedb91280542acf`）・`check_structures`

画面あり：
3. `editor_authoring.gd`・`editor_check.gd`・`editor_codex_01.gd` を1回ずつ動かし、最後の行を貼る。
4. `res://tests/bench_sim.gd` の「1刻み 平均」の行を貼る。

最後に：
5. `python tools/check_scope.py --spec docs/codex/tasks/TASK-005b_move-types.md --base origin/codex/TASK-005c-effects-data` → NG 0 件（005c を取り込んだ後なら `--base origin/prototypes-02-09`）。
6. `git status` がきれい。

## 5. やってはいけないこと
- `check_move_types.gd` を変える。差分に入っていない変更をする。
- 番号 0・1 の計算を変える。`SConstruct`・`native/third_party/` を変える。
