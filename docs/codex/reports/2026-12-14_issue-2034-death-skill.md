# #2034 倒れたときに技を撃つ（兵種の death_skill）

## 調べたこと（原作）
- 原作の人材の欄 dead_event は、倒れたときに動くイベントの名前（研究リポ REF_BATTLE_AI_MORALE「T028 Morale, death callbacks」：Unit +0x1861C、0x5789F2 から 0x4321B0）。
- 作品のデータでは、このイベントの中で `skillTroop(人, 技, dead_ok)` を呼び、倒れた人から技を撃っている。指揮官が倒れたときに、味方の攻撃・防御・魔力・技術を下げ、敵の分を上げる技（身分で4段階）に使われている。

## 直したこと
- C++：`Battle::fire_classic_part` に `dead_ok`（既定 false）。真なら持ち主が倒れていても、倒れた所から撃つ。GDExtension の `fire_classic_part` にも同じ引数（既定 false）。
- `scripts/battle_sim.gd`：兵種の欄 `death_skill` を覚え、倒れた知らせ（EV_DEATH）の刻みに撃つ（召喚の後・レベル上げの前）。技の ID なら始めの部品を撃つ。決着した刻みには撃たない。部品の番号は途中復元で変わりうるので毎回引く。撃てない技は1回だけ警告する。

## 確かめたこと
- C++：`bash core_tests/run_all.sh` 13 成功・0 失敗（classic_battle_test に dead_ok の確かめを足した）。
- `tests/check_issue_2034_death_skill.gd`：6 成功。
- check_determinism（cb28a9fe94cc8b20 のまま）、check_classic_skill 171、check_classic_missile 20、check_classic_line 19、check_issue_2017_visual_parts 16、check_issue_2013_drop_time 8、check_battle_hooks 110、check_battle_checkpoint 26、check_checkpoint_after_switch 19：成功。
- 組み立て：`scons platform=windows target=template_release use_mingw=yes`（MinGW の g++ 16.2.0、godot-cpp 4.5）。
