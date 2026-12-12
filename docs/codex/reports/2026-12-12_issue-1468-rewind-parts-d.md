# 巻き戻しの部品 段階D：技の封印と Lua の体力（#1468）

- 仕様：docs/codex/tasks/BATTLE-REWIND-PARTS.md §1.4・§1.5・§2.2 の 3・5・§3（skill_seals）・§7 D・§8 D
- コミット：0b23066f（起点 prototypes-02-09 179e3259）
- 変えたファイル：scripts/battle_sim.gd・scripts/skill_hit_lua.gd・scripts/battle_growth.gd、新しい試験 tests/check_battle_skill_seal.gd・tests/check_lua_unit_hp.gd

## 作ったもの
- Lua：skill_seal・skill_unseal・skill_sealed、unit_damage・unit_heal（量は0〜99999、要求はそれぞれ64件まで）。
- 要求の適用を §2.2 の順の共通関数 _apply_lua_result にまとめた（命中時・かけたとき・印。状態 → 体力 → 経験値 → 封印 → 印 → 保存）。
- 体力の変更は adjust_unit_hp。適用した人の hp・alive を読み直す（同じ刻みの後の命中の Lua は倒れた人として扱う）。
- 経験値は battle_growth.count_events（read_events の、知らせを消さない本体）へ命中・撃破・回復の行を通す。
- 封印は巻き戻しで戻らず、復元・途中保存の読み込みのたびに C++ へ入れ直す。戻る直前の Lua は封印→印だけ戻った後に適用（体力の要求は警告して捨てる）。
- 途中保存：封印があれば版8で skill_seals（小さい順）。版違い・型違い・範囲外・重なりは拒否。
- 段階C の指摘：rewind_holder_req への改名、rewind_can_save と復元失敗時の Lua のコメント。

## 決めた点（仕様の「段階Dで決める」）
- HIT_SCRIPT = 2^23。256 は子弾の枠（8〜12 の位）と重なるため。
- unit_heal も回復の技と同じく [5, 使い手, 相手, 0, 増えた量] で経験値を数える（同じ陣営のときだけ）。
- unit_damage の命中の経験値は頼んだ量で数える（C++ の命中と同じく、倒しすぎた分も含む）。

## 試験（成功/失敗）
check_battle_skill_seal 45/0、check_lua_unit_hp 36/0、check_battle_rewind 101/0、check_battle_rewind_lua 88/0、check_battle_timers 73/0、check_battle_checkpoint 26/0、check_strategy 成功（照合値 9d4e0516a15f36f1）、check_target_select_lua 35/0、check_ally_buff_skill 31/0、check_growth_battle 11/0、check_growth_exp 33/0、check_growth_lua 43/0、check_skill_hit_lua 39/0、check_extended_skill_hit_lua 50/0、check_battle_objectives_2 50/0、editor_lua_author_reference 22/0、render_battle_rewind 12/0

## 独立レビュー
承認。小さい点（HIT_SCRIPT のコメント、警告の戻し方）は任意。

## 次へ残すこと
- 封印は通常の近接攻撃も止めることを lua_author_reference.gd に書く（段階 E1）。
