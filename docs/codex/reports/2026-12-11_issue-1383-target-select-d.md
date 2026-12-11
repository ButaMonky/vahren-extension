# Issue #1383 成長⑤d：Lua の select_units・unit_*・status_* と「Luaで選ぶ」

- ブランチ：claude/project-thread-3c1jb4（⑤c の上。PR 1400 に ⑤c と一緒に入れる）
- 仕様：docs/codex/tasks/BATTLE-TARGET-SELECT.md（§4・§8 ⑤d・§9）
- 担当：architect（実装）、reviewer（独立レビュー：承認）、親（報告・PR）

## したこと
- 命中時・かけたときの Lua に `select_units{...}`（欄は技の target と同じ）、ユニットを読む11個（unit_hp・unit_max_hp・unit_alive・unit_side・unit_is_leader・unit_is_building・unit_person・unit_type・unit_pos・unit_distance・unit_has_status）、`status_apply`・`status_remove` を足した。
- 「Luaで選ぶ」（pick: "lua"）を動くようにした。本文には `select_caster()` と `select_candidates()`（値の表）だけを置く。候補は最大256、命令数の上限10000。count より多く返したら誤りで、その回は誰も選ばない。
- select_units を使う戦闘でも人材の番号と目印を登録する。使わない戦闘の途中保存は版28以下のまま。
- スキルエディターの「かけたときの Lua」画面の説明・関数一覧・文法確認の名前を補助の技向けに。⑤c で入った `skill.kind`（kind の無い技で止まる）を `skill.get("kind")` に直した。
- 作者向けリファレンスに16関数の説明と例。

## 決めた所
- 値だけを扱う基本の関数 ipairs・pairs・next・type・tostring・tonumber を置いた（仕様の例を動かすため）。pcall・load・ファイル・OS・string・debug・setmetatable は置かない。
- 範囲外の番号は nil（真偽は false）、負・整数でない番号は誤り（exp_* と同じ）。
- 「select_units を使う戦闘か」は本文の文字で判定（コメントにあっても登録する＝安全側）。
- エディターの「試す」では select_units は空、unit_* は nil。

## 試験
- 新規 check_target_select_lua 35/0
- check_ally_buff_skill 31、check_skill_hit_lua 39、check_extended_skill_hit_lua 50、check_growth_lua 43、check_battle_checkpoint 26、editor_ally_buff_skill 35、editor_skill_hit_lua 30、editor_skill_hit_lua_help 13、editor_lua_author_reference 22、check_b04_skill_sample 26、check_ally_heal 11、check_friendly_fire_skill 24、check_effect_period_lua_status 24、check_growth_battle 11（失敗はすべて0）。check_strategy の照合値は不変。

## 残り（#1357 の続きとして）
- ギミックの Lua で同じ関数を使えるようにする。
- ⑥ 今の攻撃・回復の技を共通の対象選びに読み替える（着弾した地点・目印の「物」・hurt で今の回復と同じ結果になる確認）。
- unit_is_building・unit_person は呼ぶたびに一覧をなめるので、重くなったら控えを持つ。
