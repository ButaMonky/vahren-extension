# #1535 探す関数 Q1：配列の小関数
- コミット：e4229575（ブランチ claude/project-thread-3c1jb4、起点 aaf0f0ac）
- 追加：scripts/lua_list_lib.gd（Lua の本文 SOURCE と GDScript の安定な並べ替え sort_order）、tests/check_lua_list_lib.gd。既存の VM には入れていない（入れるのは Q2・Q4・Q5。rand_index は呼び所ごとに渡す）。
- 関数：pick_random・random_int・take・filter・sort_by・count・contains・union・except。どれも引数の配列を書き換えず新しい配列を返す。配列は1番から隙間なく4096件まで。
- sort_by は同じ値なら元の順（安定）、desc でも同じ値は元の順。nil・数と文字の混在・NaN は誤り。
- 試験：成功94・失敗0（仕様 §13 Q1 の1〜7）。名前が既存の Lua の関数と重ならないことも確かめた。
- 仕様から外れた所：試験5は1000件→700件。1件あたり約13命令で、上限10000では1000件が通らないため。仕様書 §13 Q1-5 も直した（技の Lua で一度に扱えるのは約700件まで）。
- 決めた点：random_int(a,a) も rand_index(1) を呼ぶ。random_int の幅は 2^31 未満に制限。
