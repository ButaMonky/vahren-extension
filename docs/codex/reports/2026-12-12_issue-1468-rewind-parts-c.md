# 巻き戻しの部品 段階C：持ち主と使い手・戻る直前の Lua（#1468）

- 仕様：docs/codex/tasks/BATTLE-REWIND-PARTS.md §1.1・§1.2・§1.6・§1.7・§2.1 の 2・§8 C
- 起点：prototypes-02-09 26ef2a16（段階A・B 取り込み済み）　コミット：2bba4072
- 変えたファイル：scripts/battle_rewind.gd・battle_sim.gd・skill_hit_lua.gd・combat_skill.gd、tests/check_battle_rewind.gd・check_battle_rewind_lua.gd

## 作ったもの
- rewind_save(u)：持ち主 u・使い手 hit_attacker。別の陣営・建物・倒れた人・範囲外・戻の中は false、番号の誤りはエラー。
- 保存は使い手ごとに1件（holder・caster・skill_type を持つ）。同じ使い手の保存し直しは上書き。1戦闘1回は使い手で数える。
- 持ち主が倒れたら戻る。使い手が倒れても保存は残る。持ち主が撤退したら捨てる。区切りの後は同じ持ち主で取り直す。
- rewind_holder()、戻る直前の Lua だけの rewind_caster・rewind_fallen_tick・rewind_to_tick。
- 技の欄 rewind_lua（チャンネル 256）。戻る前の戦場で1回動き、hit_attacker＝使い手・hit_target＝倒れた持ち主、印の下限＝戻り先の刻み。戻れたときだけ印の要求を適用。状態・経験値の要求は捨てて本文ごとに1回警告。誤りで止まっても巻き戻しは行う。
- select_units の base = "unit"（base_unit）。味方・敵・include_self は base_unit の人から見た向き。

## 解釈した点
- 復元の失敗は戻してみるまで分からないため、Lua は先に動かし、戻れなければ要求を適用しない。
- 引数なしの rewind_save() は今と同じ判定と戻り値。持ち主が別の人のときだけ建物・陣営を見る。
- 保存を使い手ごとの別辞書にしたため、既存試験の「2人の保存が等しい」の比べ方を core と刻みの比較に変えた（緩めてはいない）。
- 封印の入れ直しは段階D。途中保存の版は変えない。

## 試験（headless、12 本すべて成功）
check_battle_rewind 101、check_battle_rewind_lua 88、check_battle_timers 73、check_target_select_lua 35、check_strategy（照合値 9d4e0516a15f36f1）、check_battle_checkpoint 26、check_ally_buff_skill 31、check_growth_battle 11、check_skill_hit_lua 39、check_extended_skill_hit_lua 50、render_battle_rewind 12、editor_lua_author_reference 22。追加：check_battle_objectives_2 50、check_growth_lua 43、check_b04_skill_sample 26。

## 独立レビュー
承認。小さい点（コメント・変数名）は次の段階で直す。

## 残り
段階D（封印・Lua の体力）・E1・E2。
