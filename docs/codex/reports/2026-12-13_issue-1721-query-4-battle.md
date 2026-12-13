# #1721 戦闘の人材の問い合わせ関数（LUA-QUERY-FUNCTIONS §5・段階 Q4）報告

## したこと
- `strategy_battle.gd`：`build_stage` の最後で `stage._person_snapshot = PersonQuery.snapshot(core)`（全人材、`person_order` の順、§5.1 の15欄）。戦闘中セーブの再開も `build_stage` を通るので、写しはそのまま残る。
- `person_query.gd`：
  - `find_persons`・`person_get` の Lua 本文を `FIND_SOURCE` として共通にした（戦略の Lua から移しただけで中身は同じ）。戦略の Lua と技の Lua の両方がこれを読み込む。
  - `check_snapshot(value)`：戦闘で受け取った写しの検査（配列か・行が表か・ID が空でなく重ならないか・§5.1 の欄の型）。知らない欄・欠けた欄は許す（保存の方針「読むときは知らない欄を無視、欠けた欄は既定値」に合わせた）。
- `skill_hit_lua.gd`：技の Lua（命中時・補助・印・戻る直前・合図）に次を足した。どれも読むだけ。
  - `find_persons{...}`・`person_get(id, key)`（`state` も）・`person_units(id)`・`unit_distance_to(u, x, y)`・`battle_time_left()`
  - 配列の小関数（`lua_list_lib`）。`pick_random`・`random_int` は戦闘の乱数（`native.rng_index`）。乱数を使う呼び方のときだけ進む。
  - 命令数の上限は 10000 のまま。
- `battle_sim.gd`：`_hit_lua_read` に `person_filter`・`person_sort`・`person_get`・`person_warn`・`person_units`・`battle_time_left`・`rand_index`、`_unit_read` に `unit_distance_to` を足した。写しは `setup` で受け取り `_person_snapshot_by_id` を作る。

## 小さく決めたこと（あとで変えやすい方）
- `in_battle`：出撃した本人と、まだ着いていない援軍（`_reserves`）。生死を問わない。
- 戦闘中のレベル：成長のある戦闘で、出撃した本人（1部隊だけの人）のユニットに経験値の記録があればその値。`find_persons` の `level_min`・`level_max`・`sort = "level"` と `person_get(id, "level")` のすべてに効く。
- 写しの無い戦闘（ステージ制など）：出撃枠の人材だけで、部隊から分かる欄（`id`・`name`・`leader`・`troop`（`_base_troop` か最初の兵）・`level`（`leader_level`）・`alive`）だけ作る。`faction`・`base` は `""`。写しが無いだけなら警告しない。
- 壊れた写し：出撃枠だけにして、1戦闘1回 `push_warning`（`person_query_warnings` にも残す）。
- 写しに無い欄（`troops`・`exp`・`merits` など）を `person_get` で読むと既定値（0 など）。
- `battle_time_left()`：今の戦闘は制限時間がいつもある（既定 300 秒）ので、`nil` になるのは制限の刻みが 0 以下のときだけ（今は起きない）。
- `unit_distance_to` の x・y はマス（`unit_pos` と同じ座標）。
- 戦闘につながっていないとき（エディターの下見）：`find_persons` は空、`person_get` は `nil`、乱数は「ここでは乱数を使えません」。

## 計測
- 人材 1000 人の写し：JSON で 236.2 KB、Godot の Variant で 417.5 KB（`tests/check_battle_person_query.gd` が表示）。

## 試験
- 新規 `tests/check_battle_person_query.gd`：成功 74、失敗 0（§13 Q4 の 1〜8）。
- 照合値：check_strategy `9d4e0516a15f36f1`、check_determinism `cb28a9fe94cc8b20`（変わらない）。
- 関連 76 本を回し、失敗は元から（check_battle_timeout の文法の誤り・描画の要る check_reveal と check_cutscene_gpu_parent_motion）と、並列実行での画面操作のゆらぎ（check_authored_scenario_roundtrip、単独では 54/0）だけ。
- エディター：editor_lua_author_reference 22/0、editor_skill_hit_lua_help 13/0、editor_extended_skill_hit_lua 9/0（editor_strike_hit_lua は試験用保存枠が空でない環境のため動かず）。

## 残り
- Q6（作者向けの関数一覧の件数の更新）は別段階。
