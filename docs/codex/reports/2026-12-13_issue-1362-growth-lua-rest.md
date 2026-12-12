# 成長④の残り：経験値の Lua 関数（#1362、Claude Duet）

仕様書：`docs/codex/tasks/BATTLE-GROWTH-EXP.md` §4。前半は `2026-12-11_issue-1362-growth-lua.md`。基準 `prototypes-02-09` a8676b64、ブランチ `claude-duet/1362-growth-lua`。C++ の変更はありません。

作者は就寝中で「自分で進めて」と任されたので、仕様に書かれていない点はおすすめで決め、理由をここと #1482 に残します（後から変えられます）。

## できたこと（技の命中時の Lua・補助の技のかけたときの Lua）
- 調べる：`exp_start(u)`（出撃したときの今のレベルの中の経験値。`level_start` と組）、`can_change(u)`（届いた転職先の兵種ID の配列）
- 変える：`exp_set(u, n)`（今のレベルの中を n に。0 以上。届けばレベルが上がり、減らしてもレベルは下がらない）、`level_up(u, 段)`（省略で1、1〜100。上限で止まる）
- 召喚の親子：`summon_parent(u)`（呼び手。元からいるユニットは nil）、`summon_children(u)`（呼んだ生きているユニットの番号の配列、番号の小さい順）
- 作者向けの一覧（`lua_author_reference.gd`）に4件、`LUA-INFO-CATALOG.md` の表を更新。

## 決めたこと
1. `exp_set` の増える分は `exp_add` と同じ扱い（倍率なし・内訳 script）。`exp_add` で同じことができるのと揃えるため。
2. `level_up` は経験値を足したことにしない（得た量・内訳に数えない）。今のレベルの中の経験値は残し、上がった先の必要量に届いていればさらに上がる。レベルの通知と能力の入れ直しは普通のレベルアップと同じ。
3. 仕様の `units_in_area`・`units_of_side`・`units_of_squad` は足さない。`select_units{in_area = …}`・`{side = …}`・`{persons = {…}}` で同じことができるため（後から足すのは簡単、消すのは難しい）。
4. `summoned_by_skill` は足さない。今の召喚は兵種の `summon_wave` で出るので、技との結び付きを戦闘が持っていない。召喚の技（BATTLE-SUMMON-SKILLS）が入るときにそちらで足す。
5. `on_level_up` は足さない。合図（BATTLE-HOOKS）の「レベルが上がった」で同じことができるため。
6. `on_exp_gain`（入る量を書き換える）は今は足さない。経験値は1刻みに何度も入るので、そのたびに Lua を動かすと重くなる。量を変えたい場面は `exp_rate_set`（名前つきの倍率）で作れる。必要になったら、作品の成長の設定に「成長の Lua」を1つ持たせ、入口 `_gain` 1か所で呼ぶ形で足す。

## 試験
| 試験 | 成功 | 失敗 |
|---|---:|---:|
| `check_growth_lua`（新しい関数の要求・読み取り・誤り5件、戦闘側の exp_set・level_up・上限・can_change・exp_start・召喚の親子） | 58 | 0 |
| `editor_lua_author_reference`（一覧の件数 36 → 40） | 22 | 0 |
| `check_skill_hit_lua`・`check_extended_skill_hit_lua`・`check_growth_exp`・`check_battle_level_up_popup`・`check_ally_buff_skill`・`check_battle_hooks`・`check_battle_rewind_lua`・`check_lua_unit_stat`・`check_classic_lua`・`editor_skill_exp_steal`・`check_determinism`・`check_strategy` | すべて成功 | 0 |
