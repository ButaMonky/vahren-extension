# #1762 Lua の問い合わせ Q5：ギミックの開始条件で人材・ユニットを読む

LUA-QUERY-FUNCTIONS §7（段階 Q5）。Claude Duet 担当。

## 変えたこと
- `scripts/gimmick_trigger.gd`：開始条件の api に、配列の小関数（`lua_list_lib`。乱数は渡さない）、`find_persons`・`person_get`（`person_query` の FIND_SOURCE）、`person_units`、`unit_hp`・`unit_max_hp`・`unit_alive`・`unit_side`・`unit_distance`・`unit_distance_to`、`battle_time_left` を足した。どれも読むだけ。名前と誤りの文は技の Lua と同じ。
  - `random_int` と `pick_random` の選ぶ呼び方（`n < #list`）は「ここでは乱数を使えません」。`n >= #list` は乱数を引かないので使える。
  - 戦闘につながっていない評価（読み取り係なし）では、探す関数は空、読む関数は nil、`unit_alive` は false。
  - 命令数の上限 10000 は変えていない。
- `scripts/battle_sim.gd`：`battle_query_read(what, unit, extra)` を足した。人材・残り秒は `_person_query_read`、ユニットは `_unit_read` に回す。乱数（`rand_index`）・召喚など書く名前は nil を返す。
- `scripts/gimmick_runner.gd`：上の Callable を開始条件の評価へ渡す（今の `person_lookup` などと同じ渡し方）。

## 決めた点（あとで変えやすい方）
- `unit_side` は陣営の番号をそのまま返す（0 青・1 赤・2 中立）。`unit_count(team)` は今のまま 0・1 だけ。
- 開始条件の環境には Lua の `type` などの基本関数が無い（今までどおり）。数かどうかは `~= nil` で確かめる。

## 試験
- 新規 `tests/check_gimmick_trigger_query.gd`：24 成功・0 失敗（読み取り係なし、乱数の誤り、命令数、書き換え禁止、戦闘の中で人材・体力・距離・配列の条件で始まる、二重に始まらない、待ちの台本を保存から読み直しても読める）。
- 回帰：check_gimmick_trigger 11/0、check_battle_person_trigger 12/0、check_gimmick_object_track 11/0、check_gimmick_person_control 12/0、check_gimmick_person_hold 11/0、check_gimmick_person_march 83/0、check_gimmick_particle_scrub 40/0、check_lua_list_lib 94/0、check_battle_person_query 74/0、check_battle_chapter_values 15/0、check_battle_checkpoint 26/0、check_save_additive 7/0、check_skill_hit_lua 39/0、check_target_select_lua 35/0、check_battle_hooks 110/0。
- 照合値：check_strategy hash=9d4e0516a15f36f1、check_determinism CHECKSUM cb28a9fe94cc8b20（変わらず）。
- check_gimmick_cutscene_order は `_update_cutscene_layers` の引数の数で読み込みに失敗する（この変更と関係なし。演出エディター側の変更による）。

## 次
- Q6（作者向けの一覧に開始条件で使える関数を足す）。
