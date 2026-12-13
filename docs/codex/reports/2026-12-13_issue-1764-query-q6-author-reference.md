# #1764 Lua の問い合わせ Q6：作者向けの関数一覧に探す関数と一覧の決まりを載せる

LUA-QUERY-FUNCTIONS §8（段階 Q6）。Claude Duet 担当。

## 変えたこと
- `scripts/strategy/lua_author_reference.gd`
  - 場所に「一覧の決まり」（`list`）を足した。
  - 1行の場所を「,」区切りで複数書けるようにした（`entry_contexts`・`context_label`）。同じ関数を技の Lua・ギミックの開始・一覧の決まりで何度も書かないため。挿入ボタンは、開いた入力欄の場所が含まれていれば使える。
  - 新しい行（18行）：「どこで何が使えるか」、配列の小関数（take・filter・sort_by・count・contains・union/except・pick_random/random_int）、find_persons・person_get、person_units・unit_distance_to・battle_time_left、list_candidates・list_base/list_faction/list_person、例4つ（レベルの高い順に登用／使い手の勢力から2人を呼ぶ／Lv10 未満は騎士を雇えない／敵の残りが3人以下なら）。
  - unit_hp・unit_side の行をギミックの開始でも出るようにし、unit_side の説明に中立（2）を足した。
- `tests/editor_lua_author_reference.gd`：技の命中の件数 50→63、Q6 の確認5つ（一覧の決まりで絞る、ギミックの例を実行、ギミックでも配列の小関数を読める、命中時 Lua の例を読める、すべての例が文法の検査を通る）。

## 決めた点（あとで変えやすい方）
- 共通の関数は1行で複数の場所に出す（場所を「,」で並べる）。
- 一覧の決まりは編集画面の欄が無いので、一覧から挿入はできない（読んでコピーする）。

## 試験
- editor_lua_author_reference 27/0（描画あり）
- check_battle_person_trigger 12/0、check_effect_period_lua_status 24/0（関数一覧を開く試験）
- 照合値に関わるファイルは触っていない。
