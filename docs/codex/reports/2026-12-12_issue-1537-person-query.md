# 探す関数 Q2：戦略の find_persons と person_get（#1537）

- 段階 Q2（仕様 docs/codex/tasks/LUA-QUERY-FUNCTIONS.md §13）。新規4ファイルだけで、画面・CPU・既存のスクリプトには触れていません（呼び所への接続は Q3）。
- `scripts/person_query.gd`：戦略・戦闘共通の純粋関数。`filter`（表の欄で絞って ID の配列、誤りは String）・`sort_ids`・`read`・`known_field`・`snapshot`。
- `scripts/strategy/strategy_lua.gd`：Lua の入れ物を1つ持つ。`lua_list_lib`・`find_persons{...}`・`person_get(id, key)` だけを置き、書き換える関数は置かない。
- 上限：命令数 100000、メモリ 4MiB、本文 64KiB。コンパイルは 16KiB 以下の本文を64本まで覚える。
- 乱数は `hash([seed_value, round_no, turn_index, 呼び所, 相手, 何回目か])` から使い捨てで作り、`core.rng` を進めない。

## 仕様との違い（仕様書も合わせて直した）
- `PersonQuery.read` は知らない欄で null を返す（String の値の欄と誤りの文を区別できないため）。先に `known_field(key)` で確かめる。
- `filter` は `where`・`sort`・`limit` を無視（Lua 側で処理）。`sort_ids` を追加。`run` の `extra` は `in_battle` だけ使う。
- 空の `battle_bonuses` は空の配列で返る（Lua では空の表を区別できない）。
- 4096件の打ち切りは `where`・`sort`・`limit` の後。

## レビューでの直し
- 誤りの試験が「壊れて null が返った」場合も合格していたので、`filter` の戻りが String であることを確かめる形に変更。
- 0件のときに知らない `sort` の文字が誤りにならなかった穴を直し、試験を2つ追加。
- コンパイルの覚えが最悪 64×64KiB でメモリ上限を越え得たので、16KiB を超える本文は覚えないようにした。

## 試験
- check_person_query 122/0、check_strategy_lua_host 114/0、check_lua_list_lib 94/0（SCRIPT ERROR なし）。
- check_strategy の照合値 9d4e0516a15f36f1 変更なし。

## 残り
- Q3（呼び所への接続、作者の答え待ちの相談 9・10 に関係）、Q4（戦闘側、`snapshot` を使う）。
