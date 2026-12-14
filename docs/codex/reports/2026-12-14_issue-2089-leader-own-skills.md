# #2089 隊長の型を作り直すと兵種の技が外れる

## 原因
`_leader_motion_types` は、部隊の技（leader_skill）が無い隊長でも、本人の補正（leader_battle_bonuses・装備）や能力を上げる技（leader_classic_status・部下のアシスト）があると隊長用の型を作り直す。そのとき技を渡していなかったので、兵種の欄 classic_skills の技が外れ、隊長は技を使わず、隣に来たときの通常攻撃だけになっていた。部下は兵種の型のままなので技を使っていた。

## したこと
部隊の技が無いときは、作り直す型にも兵種の classic_skills の技（1つ目と、2つ目からの技）を持たせる。

## 確かめたこと
- tests/check_issue_2089_leader_own_skills.gd 2 件通過（直す前は「作り直した隊長」が 0 回で失敗）。
- check_classic_type_skills・check_classic_status・check_issue_1894・check_issue_1929・check_issue_2058 通過。check_determinism の照合値は変わらない（cb28a9fe94cc8b20）。
- 作者の PC の大きなデータで、編成画面で組んだ弓兵の隊長が技で当てるようになった（60 秒で 0 回 → 84 回）。
