# #1468 巻き戻しの部品 段階B（時限の印）の報告
- 仕様：docs/codex/tasks/BATTLE-REWIND-PARTS.md §1.3・§2.1・§3（印）・§5（timer_lua）・§8 B
- commit：303b819a、レビュー指摘の修正 a014f4e5（起点 prototypes-02-09 b3535790）
## 変えたもの
- scripts/battle_timers.gd（新規）：時限の印の係（上書き・256件・at→seq の順・途中保存の検査と読み直し）
- scripts/skill_hit_lua.gd：timer_set / timer_set_after / timer_clear / timer_left / timer_now、印の Lua の中だけ timer_unit / timer_source / timer_name
- scripts/combat_skill.gd：timer_lua の検査と型への写し
- scripts/battle_sim.gd：timer_lua をチャンネル 257 に登録、命中時の Lua の後・レベル上げの前に _fire_timers、印があるときだけ途中保存を版8（timers・timer_seq）
- tests/check_battle_timers.gd（新規）
## 確かめたこと
- active_battle_save.gd・bridge.gd は戦闘の途中保存の版を見ていない（外枠の VERSION=1 だけ）
- チャンネル：今の最大は 64+128-1=191。timer_lua は 257、256 は段階C の rewind_lua 用
- 印の無い戦闘は版5〜7のまま、check_strategy の照合値は 9d4e0516a15f36f1 のまま
## 試験（Godot 4.7.2 Linux headless、1本ずつ）
- check_battle_timers 73、check_strategy、check_battle_checkpoint 26、check_battle_rewind 80、check_battle_rewind_lua 34、check_target_select_lua 35、check_ally_buff_skill 31、check_growth_battle 11、check_skill_hit_lua 39、check_extended_skill_hit_lua 50 すべて成功
- 追加11本（check_skill_hit_frames、check_battle_objectives_2、check_checkpoint_after_switch、check_valley_stage_checkpoint、check_growth_lua、check_b04_skill_sample、render_battle_rewind、editor_b04_skill_sample、editor_lua_author_reference、editor_skill_hit_lua）も成功。editor_skill_hit_lua は初回のみ出撃ボタンの段階で 20/21、変更前のコピーと回し直し2回は 30/30（原因未確認）
## 独立レビュー
- 中1件：1刻み64件の打ち切りで時刻が過ぎた印が残ったまま保存すると読めなかった → 検査を at<1・at>2e9 の拒否だけにし、仕様 §3 も直した。65件同じ刻みの保存→読み込みの試験を追加
## 仕様から外れた所
- 版8で占領の進みが無ければ objective_progress を持たない（版7は今までどおり必須）
- 読み込みで同じ (u, name) の重なりと 2e9 超えを拒否。timer_left は戦場の印だけを読む。下見では印の要求を出さない
- 1刻み64件は Lua を動かした件数で数える。秒の切り上げは 1e-9 以下の端数を捨てる
## 残り
- 段階C（持ち主と使い手・rewind_lua）、段階D（封印・Lua の体力）、E
