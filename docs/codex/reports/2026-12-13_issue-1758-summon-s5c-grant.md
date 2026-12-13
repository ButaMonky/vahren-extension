# 召喚と技 S5c：召喚の grant（#1758）

仕様：docs/codex/tasks/BATTLE-SUMMON-SKILLS.md §1.1（`grant`）・§1.2 の順番・§6（`summon_unit`・`summon_person` の `grant`）。

## 変えたこと
- `scripts/combat_skill.gd`：欄 `summon.grant` を受け付ける（重ならない技 ID の配列、4件まで）。係が読む形に入れる。
- `scripts/skill_hit_lua.gd`・`scripts/battle_sim.gd`：Lua の `summon_unit`・`summon_person` に `grant` を足した（同じ検査）。
- `scripts/battle_summons.gd`：出した後、⑨ の数えの前に、呼んだ全員へ並べた順で技を付ける（範囲 battle）。
- `scripts/battle_unit_skills.gd`：その場で技を付ける `grant_now`。
- `scripts/strategy/lua_author_reference.gd`：`summon_unit`・`summon_person` の説明に `grant` を足した。
- 試験：新規 `tests/check_summon_grant.gd`（15件）。`tests/check_summon_options.gd` の「grant はまだ受け付けない」の確認を「受け付ける」に直した（段階の印の確認で、照合値ではない）。

## 仕様に書いていない点の決め方（あとで変えやすい方）
- 作品に無い技・攻撃の技（召喚物には付けられない）は、技ごとに1戦闘1回警告して飛ばし、ほかの技は付ける（召喚そのものは止めない）。
- 欄の検査では技が作品にあるかは見ない（技の検査は技の一覧を持たないため。戦闘の係が警告する）。エディターでの一覧と確認は S7。

## 確かめたこと
- check_summon_grant 15/0、check_summon_options 55/0、check_skill_grant_battle 62/0、check_lua_transform 26/0、editor_lua_author_reference 22/0。
- 照合値：check_strategy `9d4e0516a15f36f1`、check_determinism `cb28a9fe94cc8b20`（変化なし）。
- 回帰：召喚（限度数・写し・C++ の口・エディターの召喚の2本）・合図・巻き戻し・途中保存・命中の Lua・保存の足し算はすべて成功。
