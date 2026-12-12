# 書き出しの前の検査で技のすべての Lua を確かめる（#1468 の残り、Claude Duet）

基準 `prototypes-02-09` 7cee0a78、ブランチ `claude-duet/1468-export-lua-check`。C++ の変更はありません。

## 変えたこと
`scripts/strategy/scenario_authoring.gd` の作品の検査（validate）は、技の Lua のうち命中時の Lua だけを組み立てていました。印の Lua（timer_lua）・戻る直前の Lua（rewind_lua）・合図の Lua（hooks の lua）・発動条件の Lua（cast_lua）・「Luaで選ぶ」（target.pick_lua）も組み立て、書き間違いがあれば「戦闘の技「名前」の欄の名前　誤りの文」で断るようにしました。名前のある合図は「合図「名前」のLua」と示します。

- 組み立ての係は技の間で使い回します（技ごとに Lua を起動し直さない）。
- Lua を起動できない環境では今までどおり何もしません。
- 戦闘中の組み立て（battle_sim.gd）は変えていません。

## 決めたこと
- #1468 の記録では「rewind_lua・timer_lua を含めるか」でしたが、同じ形で書き間違いが戦闘まで見つからない合図・発動条件・「Luaで選ぶ」も一緒に含めました（どれも戦闘で組み立てに失敗すると、その Lua が黙って動かないだけになるため）。
- 範囲技の後に残る効果などの派生の Lua（impact_field_lua など）は、元の技の命中時の Lua を写したものなので、元の技を確かめれば足ります。

## 試験
| 試験 | 成功 | 失敗 |
|---|---:|---:|
| `check_export_skill_lua`（新規：見本はそのまま通る、6種類の欄の書き間違いをそれぞれ断る、名前のある合図、直すと通る） | 10 | 0 |
| `check_b04_skill_sample`・`check_rewind_bomb_sample`・`check_hooks_sample`・`check_skill_hit_lua`・`check_target_select_lua`・`check_growth_lua`・`check_ally_buff_skill`・`check_battle_hooks`・`check_strategy`・`check_remove_status`・`check_classic_skill`・`check_effect_period_lua`・`check_chapter_person_battle_bonuses`・`check_mountain_pass`・`check_sea_fortress`・`check_returning_tide_campaign`・`check_strategy_list_rules` | すべて成功 | 0 |
| `editor_skill_hit_lua`・`editor_extended_skill_hit_lua`・`editor_skill_hooks`・`editor_b04_skill_sample`・`editor_classic_skill_tree`・`editor_skill_cast_lua` | すべて成功 | 0 |
