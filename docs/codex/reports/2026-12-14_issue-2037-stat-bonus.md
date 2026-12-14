# #2037 戦闘中の能力の足し引き（回復の弾の attr）

## 調べたこと（原作、静的解析）
- 回復の部品が当たった人への処理（0x551490）：attr を能力の表（0x68D420：hp・mp・attack・defense・magic・magdef・speed・dext・move・hprec・mprec・状態の耐性7つ・all）で引き、その能力の今の値に量を足す。足した後、上限（Unit +0xDC＋4×番号）と下限（+0x104＋4×番号）で止める。
- 上限・下限は戦闘の始めに作る（0x574780〜0x574CCE）：上限＝round(値 × 兵種の attack_max など × 0.01)（0 なら値そのもの）、下限＝max(0, 値×2 − 上限)。speed・move の下限は 10 以上で値以下。
- 状態の耐性（番号 11〜）の下限は −500（0x65BD4C）。

## 直したこと
- C++：能力の番号 `UnitStat`、`Unit::stat_bonus`（途中保存は版35の中に足した）、兵種の `VtStats::stat_max_pct`。
- 能力を読む所を `CombatModel::stat`（＝`base_stat`＋足し分、battle_combat.cpp）の1か所にまとめた。Ex 式のダメージ・弾の威力・歩く速さ、原作式の強さ・守り・技術・行動の速さ・自然回復が通る。
- `Battle::add_stat_bonus`（上限・下限で止める）。原作式の技の回復の部品の弾が当たったら、ダメージではなく回復・能力の足し引きにした（`ClassicBridge::heal_hit`）。
- GDScript：兵種の `attack_max` などを `stat_max` として渡す（unit_stats.gd）。部品の attr が能力なら `stat` を渡す（classic_skill.gd）。`get_unit_stats()` で今の能力を読める。
- 地図 docs/battle-code-map.md に「能力の読み方を変える」を足した。

## 確かめたこと
- C++：`bash core_tests/run_all.sh` 13 成功（classic_battle_test に上限・下限・回復の弾・途中保存の確かめを足した）。
- `tests/check_issue_2037_stat_bonus.gd`：7 成功。
- check_determinism（cb28a9fe94cc8b20 のまま）、check_classic_skill 171、check_classic_missile 20、check_classic_line 19、check_issue_2034_death_skill 6、check_issue_2017_visual_parts 16、check_battle_hooks 110、check_battle_checkpoint 26、check_checkpoint_after_switch 19、check_vt_damage 41、check_vt_action_speed 22、check_vt_mp 25、check_vt_status 44、check_vt_stat_names 37、check_classic_heal 7、check_classic_status 25、check_issue_1894_classic_status 24、成長の試験6本（11・29・33・55・58・17）ほか：成功。

## 残り
- move の足し引き（Ex の歩く速さとの換算）、状態の耐性・all の足し引き。
