# 報告書：#1582 Lua で能力を読む（#1482 段階⑥）

- 担当：Claude Duet
- 仕様書：docs/codex/tasks/BATTLE-VT-COMBAT.md §1・§7-6、docs/codex/tasks/LUA-INFO-CATALOG.md
- ブランチ：`claude-duet/1582-lua-unit-stat`（起点 prototypes-02-09 `85978fb`）

## できたこと
- 技の Lua（命中時・補助の技のかけたとき・印・戻る直前）と合図の Lua に `unit_stat(u, name[, key])` を足した。読むだけで、戦闘は変えない。
  - `name`：attack・defense・magic・magdef・dext・speed（行動の速さ）・move（移動の速さ）・hp（最大体力）・mp（魔力の最大）・hprec・mprec・brave・summon_max。
  - 耐性 `unit_stat(u, "consti", "火")`：属性は ID・表示名のどちらでも。書いていなければ 5、属性の一覧に無い名前は nil。
  - 自作の能力 `unit_stat(u, "custom", "名前")`：無ければ nil。
  - 知らない名前（古い名前の atk なども）・倒れた人・戦闘の外は nil。名前が文字でないときは誤り。
- 作者向けの Lua の一覧（lua_author_reference.gd）と LUA-INFO-CATALOG.md に書き足した。

## 決めたこと（変えられる）
- 値は「兵種の値＋レベルの加算」。効果・装備の一時的な倍率は入れない。
- speed は書いていなければ今の cooldown と同じ間隔の値（境目 ÷ (cooldown × 100)）。旧方式の作品でも同じ値を返す。
- mp は魔力の最大。今の魔力を読む関数は一覧に「＋」として残した。
- 発動条件の Lua（skill_cast_lua.gd）は、ユニットの番号を受け取らない作り（C++ の刻みの中から型の番号だけで呼ばれる）なので、今回は足していない。足すには C++ 側の変更が要る。

## 変更ファイル
- `prototypes/09_strategy/scripts/skill_hit_lua.gd`：`unit_stat` の Lua 側
- `prototypes/09_strategy/scripts/battle_sim.gd`：Lua からの問い合わせ（`_unit_read`）に `unit_stat` を足し、レベルの加算を控える欄を1つ足した（経験値のある戦闘は経験値の記録のレベルから求め、無い戦闘は `_set_unit_growth` で渡した加算の控えを使う）
- `prototypes/09_strategy/scripts/strategy/lua_author_reference.gd`：作者向けの一覧に1行
- `docs/codex/tasks/LUA-INFO-CATALOG.md`：能力値を「○」に
- 新規 `prototypes/09_strategy/tests/check_lua_unit_stat.gd`

## 試験（Linux、Godot 4.7.2）
- check_lua_unit_stat 19/0（新規）
- check_target_select_lua 35/0、check_battle_rewind_lua 88/0、check_rewind_bomb_sample 39/0、check_battle_hooks 110/0
- check_growth_battle 11/0、check_growth_lua 43/0、check_growth_exp 33/0
- check_vt_action_speed 22/0、check_vt_damage 41/0、check_vt_mp 25/0、check_vt_stat_names 37/0
- 照合値つき7本（check_determinism・check_switch・check_strategy・check_climb・check_effects・check_terrain_effects・check_move_types）すべて終了コード0
