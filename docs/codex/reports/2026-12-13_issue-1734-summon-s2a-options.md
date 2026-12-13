# 報告：召喚の技 S2a（#1734）

仕様：docs/codex/tasks/BATTLE-SUMMON-SKILLS.md §1.1〜§1.3・§6・§9・§12 S2（⑨ を除く）。担当：Claude Duet（#1482）。

## 作ったもの
- `scripts/combat_skill.gd`：技の欄 `summon`（squad・vanish_with_caster・seconds・level・place・place_person・follow・side）と、`unit` の兵種の配列（8件まで）を確かめる。欄 `summon` がある技は C++ に deferred（溜めの後に知らせだけ出す）として渡す。欄 `summon` が無い技は今までと同じ道。
- `scripts/battle_summons.gd`（新）：召喚の係。出す・強さを決める・陣営を決める・つなぐ・消す、を1か所で行う。出した召喚物の行を覚え、途中保存の欄 `summons` に書く（保存の版は上げない）。
- `scripts/battle_sim.gd`：EV_SUMMON_DUE を読んで出す（印の後・レベル上げの前）。刻みの終わりに消える時を見る。途中保存・巻き戻しの後につなぎ・cpu_always を入れ直す。Lua の `summon_unit` の読み取り口。
- `scripts/skill_hit_lua.gd`：`summon_unit{...}`。その場で出し、出た番号の配列を返す。1回の実行で4回・24体まで。戻る直前の Lua では使えない。
- `scripts/battle_growth.gd`：敵・中立の召喚物が呼び手の味方に当てた分・倒した分は呼び手に入れない。
- `scripts/main.gd`：敵・中立の召喚物は指示できない。人材プレイでは、自分の人材が呼んだ new_player の部隊を指示できる。
- `native/core/battle_checkpoint.cpp`：途中保存の復元で型の deferred が false に戻っていた（S2 の試験で見つけた）。notify_cast と同じく、登録した今の値を残す。保存の形は変えない。dll・so を作り直した。
- `scripts/strategy/lua_author_reference.gd`：Lua 関数一覧に summon_unit を足した。

## 決めたこと（変えやすい方を選んだ）
- S2 を S2a（①〜⑧）と S2b（⑨ 限度数）に分けた。`limits` はまだ誤りとして扱う。
- `grant`（S5）・`persons`（S3）はまだ受け付けない。
- join のときは follow を使わない（部隊はもう使い手のもの）。
- Lua の follow は `{unit = 番号, radius}`、place は caster・point（x・y）・near（番号）。技の欄の place（target・person）は Lua では使わない（番号で渡せるため）。
- 召喚物の行は消えても消さない（巻き戻しで生き返ったユニットにも同じ消える時刻・つなぎが効くように）。
- 強さ：成長のある戦闘は使い手の今のレベル、無い戦闘は出撃時の部隊のレベル。percent は切り捨て、1未満は1。

## 確かめたこと
- 新しい試験：check_summon_options 55/0、check_summon_unit_lua 25/0。
- 前からの試験：check_summon_wave 11/0、check_late_unit_types 43/0、check_summon_skill_editor 23/0、editor_summon_battle_view 5/0、editor_summon_cast_lifecycle 42/0、editor_summon_skill_particles 22/0、editor_lua_author_reference 22/0（一覧の件数を 40→41）、check_native_person_transform 9/0、check_battle_awakening_scene 14/0、check_lasting_awakening 14/0、check_awakening_keeps_person_bonuses 11/0、check_battle_hooks 110/0、check_battle_hooks_state 94/0、check_battle_timers 89/0、check_battle_rewind 101/0、check_battle_rewind_lua 88/0、check_target_select_lua 35/0、check_ally_buff_skill 31/0、check_battle_checkpoint 26/0、check_b04_skill_sample 26/0、check_battle_person_query 74/0、check_lua_list_lib 94/0、check_growth_lua 58/0、check_battle_objectives_2 50/0、check_battle_event_entry 74/0、check_save_additive 7/0。C++ の試験は全部通過。
- 照合値は変わらない（check_strategy 9d4e0516a15f36f1、check_determinism cb28a9fe94cc8b20）。

## 確かめていないこと
- new_player を実際の画面でクリックして動かす試験は、`_player_owns_squad` を直接呼ぶ形にした（画面の試験は S2b でまとめて足す）。
- 召喚が戦闘の乱数を引かないことは直接は見ていない（コードで乱数を呼んでいない）。

## 次
- S2b：⑨ 限度数 A・B・C、summon_count・summon_limit_add、途中保存の summon_counts。
- 戦闘画面の効果の層は始めに作るだけなので、あとから足した技の種類の層は S2b/S5 で扱う。
