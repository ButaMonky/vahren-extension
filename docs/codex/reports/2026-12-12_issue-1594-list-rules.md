# 探す関数 Q3：人材登用と兵の補充の一覧に Lua の決まり（#1594）

- 仕様 docs/codex/tasks/LUA-QUERY-FUNCTIONS.md §4・§13 Q3。§16-9・§16-10 は作者決定（おすすめどおり）。
- 作品 scenario に省略可の `list_rules`（`recruit`・`hire`）。Lua は候補を絞る・並べるだけで、候補に無い物は足せない（捨てて警告）。保存の `version` は 1 のまま。
- core.gd：`recruit_candidates(bid, fid)`・`hire_types_for(pid)`・`list_rules_problem`。`recruit()` は「一覧の決まりで登用できません」、`can_hire_type()` は「一覧の決まりで雇えません」を返す。CPU の登用と補充も同じ一覧を使う。
- CPU の補充（レビューで直した）：`hire_rules` の無い勢力は従来の道（お金が単価の2倍以上、今の兵種→だめなら soldier）のまま、選んだ兵種が規則で外れたときだけ次の候補にし、無ければ補充しない。全部を通す規則なら規則なしと CPU の行動・お金が一致することを試験で確認。
- strategy_lua.gd：`list_candidates`・`list_base`・`list_faction`・`list_person` と文法の検査。乱数は `core.rng` を進めない。
- strategy_main.gd：`_open_recruit`・`_open_hire`・登用ボタンの有効無効を新しい関数に。
- scenario_authoring.gd の作品の検査（validate）で `list_rules` の誤りを知らせる。
- 誤り・上限超え・配列でない返り値は今の一覧のまま、警告は規則と種類ごとに1回（ログには積まない、保存しない）。
- Lua が動く回数：補充の画面は開くと「1＋兵種数」回、CPU の補充は1件で2回（cpu_next と hire_troops）、登用は一覧を作るたびに1回。規則が無い作品では動かない。
- 試験：check_strategy_list_rules 59/0、editor_strategy_list_rules 8/0（本物のクリックと Esc）、check_strategy の照合値 9d4e0516a15f36f1 不変、check_strategy_reinforcements 43/0・check_strategy_lua_host 114/0 ほか関係する既存試験も合格。
- 計測：人材229・拠点60・両方の規則ありで CPU の1巡が 42〜92 ms 増える（目安 50 ms 前後。合否ではなく表示）。
