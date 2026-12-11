# BATTLE-TARGET-SELECT：補助の技と共通の対象選び（成長⑤）

- Issue：#1383（#1357 成長の続き。前の仕様は `BATTLE-GROWTH-EXP.md`）。図は作者の共有フォルダ `ui/target-selector.png`・`ui/ally-buff-skill.png`。
- 作者の決定（2026-12-11）
  1. 補助の技（味方を強くする技）の対象は4種：**範囲内の味方全員**（士気向上）／**範囲内の味方1人**（歌唱。まだかかっていない人を近い順）／**人材IDで名指し**／**範囲に関係なく味方全員**（大きな半径ではなく「全体」という指定。距離を計算しない）。
  2. 対象選びは攻撃・回復・強化で共通の形：**基準 × 形 × 絞り込み × 選び方**。
  3. 計算は C++（`native/core/battle_core.*`）に**1か所だけ**作る。まずは補助の技で使う。今の攻撃・回復の技は後の段階で「決まった組み合わせ」として読み替える（**今回は変えない**）。保存済みの技データはそのまま同じに動く。
  4. 補助の技は既存の状態（`effect_defs`）をかけ、任意で「かけたときの Lua」（既存の `on_hit_lua` の形）を動かす。
  5. Lua 関数の名前は「分野_動作」（`select_`、`unit_`、`status_`）。
  6. 友軍誤射は技ごとの `friendly_fire` 0/1/2（既存）のまま。
- 起点：`prototypes-02-09`。段階ごとに 1 Issue・1 PR（§7）。前の段階の取り込み後に次へ（⑤c と ⑤d だけは並べてよい）。
- **イベントエディターのファイルには絶対に触れない**（Codex が作業中）：`scripts/strategy/scenario_event_editor.gd`・`scenario_event.gd`・`scenario_event_view.gd`・`cutscene_editor.gd`、外枠の `strategy_map_editor.gd` も今回は触らない。

## 0. 今の作り（2026-12-11 調査、HEAD d901b902）
- 技は作品の `battle_skills`（ID → 技）。人材は `battle_skill` に1つだけ持ち、出撃時に `combat_skill.gd` の `apply()` が**隊長の兵種の攻撃を技で置き換えた型**を作る。
- 回復 `kind: "ally_heal"`（`reach`・`amount`）：C++ `Battle::resolve_ally_heals`（`step` の最後、設置技の後）。味方の傷が一番大きい1人（同じなら近い方、さらに同じなら番号の小さい方）を射程内から選ぶ。回復の型は**攻撃しない**（`battle_core.cpp` 1187・1238・1251・1257 行付近の `ally_heal_amount > 0` の判定）。発動の待ちは型の `cooldown × m_cooldown`。通知 `EV_HEAL`（=5）。
- 範囲の当たり：`resolve_area_impact`（中心からの距離 ≤ 半径 + 相手の体の半径）、`splash_hits`（敵は全部、味方は `friendly_fire`）、`area_victims`（番号順に並べ直す）。
- 状態：`Battle::apply_effect(unit, def, stacks)` → `add_stacks`。能力の補正は次の通常計算から効く（`modifier_applied`）。
- 命中時の Lua：`skill_hit_lua.gd`。GDScript が刻みの後に `EV_HIT` を読んで実行。`hit_target()`・`hit_attacker()`・`apply_status(id)`・`exp_*` など。命令数の上限 10000、本文 64KB。
- 発動条件の Lua：`skill_cast_lua.gd`。C++ の計算の途中で `step_author_lua` の Callable から呼ばれ、値（体力など）だけを受け取る。
- 乱数：自前の `Rng`（PCG32）。選ぶときは `(uint64_t(rng.next_u32()) * count) >> 32` の形を既に使っている。
- 途中保存：`battle_checkpoint.cpp` の `VERSION = 28`。使う機能があるときだけ版を上げて書く（無い戦闘は古い版のまま）。型（`UnitType`）は保存せず、復元時に登録し直す。
- 地図の名前付きの点 `points`・区域 `areas` は `battle_map.gd` が `points`（Vector2）・`areas`（Rect2i）に読み込み済み。

## 1. データ

### 1.1 新しい技の種類 `ally_buff`（補助）
```json
"battle_skills": {
  "morale": {"name": "士気向上", "kind": "ally_buff", "reach": 6, "cooldown": 20,
    "status": "morale_up", "stacks": 1,
    "target": {"shape": "circle"},
    "on_hit_lua": "exp_rate_set(hit_target(), \"士気\", 1.5, 30)"},
  "song": {"name": "歌唱", "kind": "ally_buff", "reach": 6, "cooldown": 6, "status": "song",
    "target": {"shape": "circle", "skip_affected": true, "pick": "nearest", "count": 1}},
  "king_guard": {"name": "王を守る加護", "kind": "ally_buff", "reach": 1, "cooldown": 30, "status": "guard",
    "target": {"shape": "all", "persons": ["king"]}},
  "drum": {"name": "全軍の鼓舞", "kind": "ally_buff", "reach": 1, "cooldown": 60, "status": "drum",
    "target": {"shape": "all"}}
}
```
| 欄 | 意味 | 既定・範囲 |
|---|---|---|
| `reach` | 円・扇の半径の既定（`target.radius` が無いとき）。既存の `valid()` どおり 0 より大きく 20 以下 | 必須 |
| `cooldown` | 待ち時間（秒）。この技の型の `cooldown` を置き換える | 必須、0.1〜600 |
| `first_delay` | 戦闘開始から最初に使えるまでの秒 | 0、0〜600 |
| `status` | かける状態の ID（`on_hit_effect_ids()` に出る、続く時間のある状態） | `status` か `on_hit_lua` の少なくとも一方が必須 |
| `stacks` | 1回にかける重ね数 | 1、1〜16 |
| `cast_when` | `"missing"`：選んだ人の中に**まだかかっていない人（重ねられる状態なら上限未満の人）が1人以上**いるときだけ使う。`"any"`：選んだ人が1人でもいれば使う | `status` があれば `"missing"`、無ければ `"any"` |
| `target` | §1.2 の対象選び | 省略時 `{"shape": "circle"}` |
| `on_hit_lua` | かけたときの Lua。かかった1人ずつ呼ぶ（`hit_target()`＝かかった人、`hit_attacker()`＝使った人、`hit_damage()`＝0） | 任意 |
| `cast_lua` | 既存の発動条件。`target_hp()` などは選んだ先頭の人の値 | 任意 |
- `friendly_fire`・`on_hit_effect`・`exp_steal`・弾や粒子の欄は `ally_buff` では**誤り**（`valid()` が偽）。
- 補助の技を持つ隊長は**攻撃しない**（今の回復と同じ。人材の技は1つだけのため）。

### 1.2 対象選びのブロック `target`（共通の形）
| 分類 | 欄 | 値 | 既定 |
|---|---|---|---|
| 基準 | `base` | `"self"`（使う人）／`"person"`（`base_person` の人材がいる所）／`"mark"`（`base_mark` の地点、区域なら中心）／`"target"`（狙っている相手）・`"impact"`（着弾した地点）は**攻撃の読み替え用に予約**（`ally_buff` では誤り） | `"self"` |
| 形 | `shape` | `"circle"`（`radius`）／`"fan"`（`radius`・`angle` 度、向きは使う人の向き）／`"line"`（`length`・`width`、向きは同じ）／`"area"`（`area`＝地図の区域名）／`"all"`（**範囲の計算をしない**） | `"circle"` |
| | `radius` 0.05〜64、`angle` 1〜360、`length` 0.05〜64、`width` 0.05〜16 | | `radius`＝技の `reach` |
| 絞り込み | `side` | `"ally"`／`"enemy"`／`"both"`。`enemy` のときの味方の巻き込みは技の `friendly_fire`（後の攻撃の読み替え用） | `"ally"` |
| | `roles` | `"leader"`・`"troop"`・`"building"` の配列（召喚物は兵に入る） | `["leader", "troop"]` |
| | `include_self` | 使う人自身を入れるか | `true` |
| | `persons` | 人材ID の配列（その人材の隊長ユニットだけ） | なし |
| | `unit_types` | 兵種ID の配列 | なし |
| | `in_area` | 地図の区域名（その中にいる人だけ） | なし |
| | `with_status`／`without_status` | 状態ID（その状態がかかっている／いない人だけ） | なし |
| | `skip_affected` | この技の `status` がもうかかっている人を除く（重ねられる状態は上限に達した人を除く） | `false` |
| | `hp_below` | 体力が最大の○％以下の人だけ（0〜100） | なし |
| 選び方 | `pick` | `"all"`（全員）／`"nearest"`（基準から近い順）／`"hp_low"`（体力の割合が低い順）／`"hurt"`（減った量が多い順。今の回復と同じ並び）／`"random"`／`"lua"` | `"all"` |
| | `count` | 何人まで（`all` では使わない） | 1、1〜64 |
| | `pick_lua` | `pick: "lua"` のときの本文（§4.3） | `lua` のとき必須 |
- 省略時の動き：`target` が無い `ally_buff` は「使う人から `reach` の円の中の味方の隊長と兵、全員」。
- **`target` は今回は `ally_buff` だけで有効**。他の種類の技に `target` があれば `valid()` は偽（保存済みの攻撃・回復の技は1文字も変えずに今と同じに動く）。
- 名前（人材ID・兵種ID・地点・区域・状態）が作品や地図に無いときは誤りにしない。戦闘では「当てはまる人がいない」として扱い、警告を戦闘ごとに1回だけ出す。状態ID は `valid()` で確かめる（`status` と同じ条件）。

## 2. C++（`battle_core.h/.cpp`、`battle_checkpoint.cpp`、`battle_native.*`）

### 2.1 型
```cpp
enum TargetBase  { TB_SELF = 0, TB_TARGET = 1, TB_IMPACT = 2, TB_PERSON = 3, TB_MARK = 4 };
enum TargetShape { TS_CIRCLE = 0, TS_FAN = 1, TS_LINE = 2, TS_AREA = 3, TS_ALL = 4 };
enum TargetSide  { SIDE_ALLY = 0, SIDE_ENEMY = 1, SIDE_BOTH = 2 };
enum TargetRole  { ROLE_LEADER = 1, ROLE_TROOP = 2, ROLE_BUILDING = 4 };
enum TargetPick  { PICK_ALL = 0, PICK_NEAREST = 1, PICK_HP_LOW = 2, PICK_HURT = 3, PICK_RANDOM = 4, PICK_LUA = 5 };
constexpr int TARGET_COUNT_MAX = 64, TARGET_LUA_CANDIDATES_MAX = 256;

struct TargetMark { int shape = 0; Vec2 point; int x0 = 0, y0 = 0, x1 = 0, y1 = 0; };  // 0=点 1=四角（両端のマスを含む）

struct TargetSpec {
	int base = TB_SELF, base_ref = -1;          // 人材の番号か目印の番号
	int shape = TS_CIRCLE, area = -1;           // area = 目印の番号（四角）
	float radius = 0, angle = 360, length = 0, width = 0;
	int side = SIDE_ALLY, roles = ROLE_LEADER | ROLE_TROOP;
	bool include_self = true, skip_affected = false;
	std::vector<int> persons, types;            // 小さい順に並べて渡す
	int in_area = -1, with_status = -1, without_status = -1;
	float hp_below = -1;                        // 負 = 使わない。0〜100
	int pick = PICK_ALL, count = 1;
};

struct AllyBuffDef { bool enabled = false; int effect = -1, stacks = 1; bool cast_when_missing = true; float first_delay = 0; };

// 「Luaで選ぶ」：候補（番号の小さい順）を渡し、選んだ番号を返してもらう。
struct TargetPickRow { int unit; float hp, max_hp, distance; bool leader; int person, type; };
using TargetPickHandler = std::function<std::vector<int>(const Unit &caster, int profile, const std::vector<TargetPickRow> &candidates)>;
```
- `UnitType` に `TargetSpec target; AllyBuffDef ally_buff;` を足す。`Unit` に `int person = -1;`（隊長ユニットだけに付く人材の番号）。
- 設定の関数：`int add_target_mark(const TargetMark &)`（`begin` より前、番号は足した順）、`bool set_unit_type_target(int type, const TargetSpec &)`、`bool set_unit_type_ally_buff(int type, const AllyBuffDef &)`、`void set_unit_person(int unit, int person)`。範囲外の番号・不正な値は偽を返し何もしない。

### 2.2 選ぶ関数（1か所だけ）
```cpp
// 結果は out に入る（毎回 clear）。乱数は random のときだけ使う。
void Battle::select_targets(const Unit &caster, int profile, const TargetSpec &spec,
		Vec2 base_point, Vec2 direction, std::vector<int> &out, const TargetPickHandler *lua);
bool Battle::target_base_point(const Unit &caster, const TargetSpec &spec, Vec2 &point) const;  // 人材が倒れた・いない、目印が無い → 偽
```
決まった処理順（**辞書や unordered の並びに頼らない**）：
1. 候補集め：`units` を**番号の小さい順**に1回なめる。生きている／`side`（味方＝同じ team、敵＝違う team。`enemy` のときの味方は `splash_hits` と同じ `friendly_fire` の規則）／`roles`（隊長＝`squads[u.squad].leader == u.id`、建物＝`fixed`、それ以外は兵）／`include_self`／`persons`・`types`（二分探索）／`in_area`／状態（`active` を二分探索）／`skip_affected`／`hp_below`（`hp * 100 <= hp_below * max_hp`）。
2. 形：`all` は判定しない。`circle` は `|p − 中心|² ≤ (radius + 相手の半径)²`（`resolve_area_impact` と同じ）。`fan` は円の判定に加え、中心から相手への向きと `direction` の角度が `angle/2` 以下（中心と同じ位置は入る）。`line` は `direction` 方向の投影 0〜`length`、横のずれ ≤ `width/2 + 相手の半径`。`area` は相手の位置のマス（`floor`）が四角の中。
3. 並べる：`nearest` は中心からの距離²、`hp_low` は `hp/max_hp`、`hurt` は `max_hp − hp` の大きい順→距離（`resolve_ally_heals` と同じ「体の縁どうしの隙間」）。**同じ値は番号の小さい順**。`all`・`random`・`lua` は番号順のまま。
4. 選ぶ：`all` は全部。`nearest`・`hp_low`・`hurt` は先頭から `count` 人。`random` は候補が `count` 以下なら全部（乱数を使わない）、多ければ番号順の列に部分的なフィッシャー–イェーツ（`(uint64_t(rng.next_u32()) * 残り) >> 32`）で `count` 人。`lua` は候補が 256 人を超えたら近い順（同じなら番号順）の先頭 256 人に縮めてから番号順で渡し、返った番号を「候補にある・重複しない」ものだけ返った順に残し、`count` で打ち切る。`lua` が無効（Callable 無し）なら空。
- 浮動小数点は既存の `float` と `Vec2` だけで計算し、新しいコンパイラの設定を足さない。

### 2.3 補助の技の発動（`Battle::resolve_ally_buffs(casts, picks)`）
- 呼ぶ場所：`step` の `resolve_ally_heals` の**直後**、`scripted_casts.clear()` の前。`has_ally_buffers`（型に補助があるか）か指定技があるときだけ。
- 使う人を `units` の番号順に見る。指定技（`scripted_cast`）の扱いは回復と同じ（そのときの型は指定の profile）。条件：生きている・建物でない・`cooldown <= 0`・`tick >= next_search`。
- 基準点：`target_base_point`。偽なら `next_search = tick + rules.retarget_interval_ticks` にして次へ。向きは `caster.facing`。
- `select_targets` → 空、または `cast_when_missing` で「まだかかっていない人」がいない → `next_search = tick + retarget_interval_ticks`（毎刻みの全員なめを避ける）。
- `casts.permits(caster, 先頭の人, tick, profile)` が偽なら同じく次の判定へ。
- かける：選んだ順に `add_stacks(target, effect, stacks, false)`（`effect < 0` ならかけない）、1人ごとに `events.push_back({EV_BUFF, caster.id, target.id, 0, (float)stacks, profile})`（`EV_BUFF = 6`）。**先の人の結果は後の人の選びに見える**（同じ刻みの2人の歌い手は別の人にかける）。
- 後始末：`caster.cooldown = type.cooldown * caster.m_cooldown`。選んだのが自分以外の1人なら、その人の方を向く。
- 補助の型は攻撃しない：回復と同じ4か所（1187・1238・1251・1257 行付近）に `|| type.ally_buff.enabled` を足す。
- 開始時の待ち：ユニットを作る所（`battle_core.cpp` 163 行付近）の `u.cooldown = rng.range(0, t.cooldown)` は**乱数を引いたまま**（他の兵の乱数の列を変えない）、補助の型だけその後で `first_delay` に置き換える。

### 2.4 Lua の `select_units` 用の読み出し（⑤a で作っておく）
- `std::vector<int> Battle::select_for_script(int caster, const TargetSpec &spec)`：刻みの**外**（GDScript が命中時の Lua を動かす時）だけ呼ぶ。`pick` が `lua` なら空。`random` は戦闘の `rng` を使う（呼ぶ順は通知の順なので決まる）。

### 2.5 GDExtension（`battle_native.*`）
- `add_target_mark(shape: int, a: Vector2, b: Vector2) -> int`、`set_unit_type_target(type: int, spec: Dictionary) -> bool`（数に直した値を受ける。キーは §1.2 と同じ名前で、文字の名前の代わりに番号）、`set_unit_type_ally_buff(type, effect, stacks, cast_when_missing, first_delay) -> bool`、`set_unit_person(unit, person)`、`select_units(caster: int, spec: Dictionary) -> PackedInt32Array`、`get_buff_events() -> PackedFloat32Array`（[術者, 相手, 重ね数, profile] の並び）。
- `step_author_lua(effect_mask, effect_eval, cast_mask, cast_eval, pick_mask := PackedByteArray(), pick_eval := Callable())`：**後ろに既定値つきで足す**（今の呼び出しはそのまま動く）。`pick_eval.call(profile, caster, rows: Array[PackedFloat32Array]) -> PackedInt32Array`。
- 古い戦闘ライブラリとの組み合わせは `has_method(&"set_unit_type_ally_buff")` で確かめ、無ければ補助の技の型を登録せず警告（技は攻撃しない普通の兵になる）。

### 2.6 途中保存
- **版を 29 に上げる**：`Unit.person` を保存。人材の番号を持つユニットがいる戦闘だけ版 29 で書く。版 28 以下は `person = -1` で読み、GDScript が §3.2 の対応表から `set_unit_person` で付け直す。
- 型・目印・選びの設定は保存しない（復元時に登録し直す。今の型と同じ）。待ち時間は `cooldown`・`next_search`（保存済み）、状態は `active`（保存済み）なので他は増やさない。

## 3. GDScript（データと戦闘）

### 3.1 `scripts/combat_skill.gd`
- `static func ally_buff(name) -> Dictionary`：`{"name", "kind": "ally_buff", "reach": 6.0, "cooldown": 10.0, "target": {"shape": "circle"}}`（`status` は空、エディターで選ぶ）。
- `valid()`：§1 の規則。`supports_hit_lua()` は `accepts_on_hit(kind) or kind == "ally_buff"` に。`target` は `static func target_problem(target, skill, effect_defs) -> String`（空なら正しい）にまとめ、エディターの表示にも使う。`pick_lua` は `CastLua.SOURCE_LIMIT` 以下。
- `apply()`：`copy["ally_buff"] = {...}`、`copy["target"] = target.duplicate(true)`、`copy["cooldown"] = skill.cooldown`、`copy["ranged"] = true`。他の種類の技には `target` を書かない。`native_method("ally_buff")` は `&"set_unit_type_ally_buff"`。

### 3.2 `scripts/battle_sim.gd`
- 人材の番号：この戦闘の人材ID を**文字の順に並べた位置**。隊長ユニット（増援の出撃時も）に `set_unit_person`。復元後にも付け直す。
- 目印：地図の `points`・`areas` を**名前の文字順**に `add_target_mark`。名前 → 番号の表を持つ。
- 型の登録後、`ally_buff` を持つ型に、名前を番号に直して `set_unit_type_target`・`set_unit_type_ally_buff`。兵種ID は、その兵種を元にした型の番号を全部入れる。
- かけたときの Lua：`_apply_skill_hit_lua` が `EV_HIT` と同じ形で `EV_BUFF` も読み、型に `on_hit_lua` があれば1人ずつ実行（`hit_damage()` は 0）。経験値の要求も今と同じ流れで使える。
- 経験値（`battle_growth.gd`）：`EV_BUFF` では入れない（Lua の `exp_add` で作れる。§9-4）。

## 4. Lua（⑤d）

### 4.1 対象を選ぶ：`select_units{...}`
- 表のキーは §1.2 と同じ（`base`・`shape`・`radius`…`pick`・`count`）。返り値は**ユニット番号の配列**（並びは §2.2 のとおり）。`base = "self"` は `hit_attacker()`。`pick = "lua"` は使えない（誤り）。
- 例：`for _, u in ipairs(select_units{shape = "circle", radius = 4, side = "ally"}) do status_apply(u, "morale_up") end`
- 使える場所：**命中時の Lua と、補助の技のかけたときの Lua**（どちらも刻みの外で動く）。発動条件の Lua と「Luaで選ぶ」本文は計算の途中で呼ばれるので**使えない**（関数を置かない）。どの場所でも同じ関数にする方針（作者に確認中）は、計算の外で動く場所に順に広げる。
- 名前の衝突：Lua には元から `select`（引数を数える関数）があるため、`select{...}` という名前は**使わない**（§9-1）。

### 4.2 読む・かける関数（最小セット）
- `unit_hp(u)`・`unit_max_hp(u)`・`unit_alive(u)`・`unit_side(u)`（0 青 1 赤）・`unit_is_leader(u)`・`unit_is_building(u)`・`unit_person(u)`（人材ID、無ければ ""）・`unit_type(u)`（兵種ID）・`unit_pos(u)`（x, y の2つを返す）・`unit_distance(a, b)`・`unit_has_status(u, id)`
- `status_apply(u, id [, 重ね数])`・`status_remove(u, id)`：要求として貯め、Lua の後に番号順ではなく**要求の順**に `apply_effect`／`remove_effect`。今の `apply_status(id)`・`remove_status(id)` は `hit_target()` への同じ処理として残す。
- 範囲外の番号・倒れた人は読む関数で `nil`／`false`、かける関数では何もしない。要求は1回の実行で 64 件まで（越えたら誤り）。

### 4.3 Luaで選ぶ（`pick: "lua"`）
- 本文の中で `select_caster()`（使う人の番号）と `select_candidates()`（候補の表の配列。1件＝`{u=番号, hp=, max_hp=, dist=, leader=真偽, person="ID", type="兵種ID"}`、番号の小さい順、最大 256 件）を使い、**選んだ番号の配列を return** する。
- 例（体力が一番低い隊長）：`local best; for _, c in ipairs(select_candidates()) do if c.leader and (not best or c.hp < best.hp) then best = c end end; return best and {best.u} or {}`
- 上限：候補 256 件、返す数は `count`（最大 64）。命令数 10000（既存と同じ）。誤り・上限越え・表以外を返したら、その回は誰も選ばず、警告は本文ごとに戦闘で1回。`unit_*`・`select_units` は置かない（値は表で渡す）。

## 5. スキルエディター（⑤c）
- 触るファイル：`scripts/strategy/combat_skill_editor.gd`（「技を追加 ▾」に「補助を追加」、`ally_buff` の欄の並べ方、下の新しい部品を呼ぶだけ）、**新規** `scripts/strategy/combat_skill_target_panel.gd`（対象の欄）、新規の試験。**触らない**：§冒頭のイベントエディターのファイルと `strategy_map_editor.gd`。
- 右側の欄（`_settings`）に出すもの：
  - 対象（`OptionButton`、名前 `SkillBuffTarget`）：「範囲内の味方全員」→`{"shape":"circle"}`／「範囲内の味方1人（まだかかっていない人を近い順）」→`{"shape":"circle","skip_affected":true,"pick":"nearest","count":1}`／「人材を名指し」→`{"shape":"all","persons":[ID]}`／「範囲に関係なく味方全員」→`{"shape":"all"}`
  - 範囲（マス）`SkillBuffRadius`（`reach` を直す。範囲の2つのときだけ表示）、人材 `SkillBuffPerson`（作品の人材を名前で選ぶ。名指しのときだけ）
  - かける状態 `SkillBuffStatus`（`on_hit_effect_ids()` と「なし（Luaだけ）」）、重ね数 `SkillBuffStacks`、待ち時間（秒）`SkillBuffCooldown`、自分にもかける `SkillBuffSelf`（`include_self`）
  - 既存の「発動条件の Lua」ボタンと「命中時の Lua」ボタン（文言は「かけたときの Lua」）をそのまま使う。
- 手で書いた4種以外の `target`（扇・目印・Luaで選ぶなど）は「詳細（データで設定）」と表示し、**対象の欄を変えるまで中身を書き換えない**。対象を選び直したら4種の形で置き換える。
- 下見（`SkillPreview`）：範囲の2つは円、全体は「全体」の文字、名指しは人材名だけの簡単な絵（粒子は今回なし）。

## 6. checkpoint と dll
- 途中保存：**版 29**（§2.6）。⑤a で上げる。
- C++ を変えるのは **⑤a だけ**。⑤a で Linux `.so` と Windows `.dll` を作り直して同梱し、作者に Windows での起動確認を頼む。⑤b〜⑤d は C++ を変えない（変える必要が出たら止めて相談）。`SConstruct` は変えない。

## 7. 段階（1 Issue・1 PR ずつ）
| 段階 | 作業ブランチ | さわってよいファイル | 依存 |
|---|---|---|---|
| ⑤a C++ の対象選びと補助の発動 | `claude/project-thread-3c1jb4`（段階ごとに作り直す） | `native/core/battle_core.h/.cpp`、`battle_checkpoint.cpp`、`native/godot/battle_native.h/.cpp`、新規 `native/core_tests/target_select_test.cpp`、`bin/` の .so/.dll | なし |
| ⑤b データと戦闘 | `claude/project-thread-3c1jb4`（段階ごとに作り直す） | `scripts/combat_skill.gd`、`scripts/battle_sim.gd`、`scripts/battle_growth.gd`（`EV_BUFF` を読み飛ばすだけ）、新規 `tests/check_ally_buff_skill.gd`、見本 `data/strategy/b04_skill_sample/scenario.json` に技と状態を足す（既存の技は変えない） | ⑤a |
| ⑤c スキルエディター | `claude/project-thread-3c1jb4`（段階ごとに作り直す） | §5 のファイル、新規 `tests/editor_ally_buff_skill.gd` | ⑤b |
| ⑤d Lua | `claude/project-thread-3c1jb4`（段階ごとに作り直す） | `scripts/skill_hit_lua.gd`、新規 `scripts/target_pick_lua.gd`、`scripts/battle_sim.gd`、`scripts/strategy/lua_author_reference.gd`、新規 `tests/check_target_select_lua.gd` | ⑤b（⑤c と並べてよい。ファイルが重ならない） |
- 攻撃・回復の技をこの形に読み替えるのは **⑥（別 Issue）**。そこで `base: target/impact`、目印の「物」、`hurt` で今の回復と同じ結果になる確認を行う。

## 8. 合格試験
### ⑤a（C++ 単体、`target_select_test.cpp`。組み立ては `unit_growth_test.cpp` と同じ1行）
1. 円・全員：半径の内（体の半径ぶんの縁を含む）だけ、敵・建物（`roles` 無し）・倒れた人は入らない、`include_self` の真偽。並びは番号順。
2. 歌唱：`skip_affected`＋`nearest`＋`count 1` で、3回の発動が近い順に別々の人へ。全員かかったら使わず、待ち時間が減らないまま `next_search` だけ進む。同じ刻みの2人の歌い手が別の人を選ぶ。
3. 全体：地図の端と端でも全員。`persons` で名指しの1人だけ。その人が倒れたら使わない。
4. 扇・直線・区域の境目（角度ちょうど、幅ちょうど、四角の端のマス）。
5. `hp_low`・`hurt` の並びと、同じ値のときの番号順。`hurt`＋`count 1`＋射程の円が、同じ配置で `resolve_ally_heals` と同じ人を選ぶ。
6. `random`：同じ種なら同じ結果。候補が `count` 以下なら乱数の状態が変わらない。補助の技が無い戦闘の乱数の列・結果が変更前と同じ。
7. Luaで選ぶ：候補に無い番号・重複・`count` 越えが除かれる、空なら使わない、Callable 無しでも落ちない。
8. かける：状態が重なり、次の刻みから `m_atk` などに効く。`EV_BUFF` が選んだ順に出る。`cooldown` が `型の cooldown × m_cooldown`。補助の隊長は攻撃しない。`first_delay` が効く。
9. 途中保存：版 29 の往復で `person`・状態・待ち時間が同じ、版 28 の保存を読める（`person = -1`）、人材番号の無い戦闘は版 28 以下のまま書く。
10. 既存の `friendly_fire_test`・`unit_growth_test`・`arrive_facing_test` が通る。
### ⑤b（`check_ally_buff_skill.gd`、headless）
- `valid()`：4種の例が真、`status` も Lua も無い・`target` を他の種類に付けた・`base: target` を補助に付けた・範囲外の数値が偽。既存の見本の技がすべて今と同じ真偽。
- 戦闘：4種それぞれで、かかる人・かからない人・待ち時間の後の再使用。かけたときの Lua がかかった人ごとに1回動き、`exp_rate_set` が効く。途中保存→復元の後も名指しが効く。名前の無い人材・区域で落ちず警告1回。
- 回帰：`check_ally_heal`・`check_skill_hit_lua`・`check_friendly_fire_skill`・`check_battle_checkpoint`・`check_b04_skill_sample` が通る（照合値が動くなら理由を書く。合格値を勝手に緩めない）。
### ⑤c（`editor_ally_buff_skill.gd`、描画あり。**`root.push_input` で実際のマウスとキーを流す**、`editor_skill_exp_steal.gd` と同じやり方。#1354 の教訓）
- 「技を追加 ▾」→「補助を追加」を実クリックで押し、4種の対象をそれぞれ選ぶ→技の `target` が §5 の形になる。範囲・人材・状態・重ね数・待ち時間・自分にも、を入力→保存→読み直しで残る。名指しで範囲の欄が隠れる。
- 手書きの扇の `target` が、他の欄を直しても書き換わらない。回復・槍突きの欄が今と同じ。既存の `editor_skill_workspace`・`check_skill_editor_f8`・`check_heal_skill_editor`・`editor_skill_hit_lua`・`editor_skill_exp_steal` が通る。
### ⑤d（`check_target_select_lua.gd`、headless）
- `select_units` が C++ と同じ並びを返す、`pick="lua"` は誤り、発動条件の Lua に `select_units` が無い。`unit_*` の値、`status_apply/remove`、旧名 `apply_status` が今と同じ。Luaで選ぶの候補の表・上限・誤りの扱い。`lua_author_reference.gd` に全関数の説明と例が載る。既存の `editor_lua_author_reference`・`editor_skill_hit_lua_help`・`check_extended_skill_hit_lua`・`check_skill_hit_lua` が通る。

## 9. 決めた点（2026-12-11、作者が就寝前に「全部許可するので自由に」と任せたため、すべておすすめで決定。起きてから見直せる）
1. **Lua の関数名**：Lua に元からある `select` とぶつかるので `select{...}` は避けたい。→ おすすめ `select_units{...}`（「分野_動作」にも合う）。
2. **補助の技を持つ隊長は攻撃しない**（今の回復と同じ。人材の技が1つだけのため）。→ おすすめ：今回はこのまま。「1人が攻撃と補助の両方を持つ（技を複数持つ）」は別の Issue。
3. **プレイヤーの部隊でも自動で使う**か。→ おすすめ：はい（今の回復と同じ）。手動で使わせる操作は後で。
4. **補助で経験値を入れる決まり**（回復の `exp_heal` のような `exp_buff`）を作るか。→ おすすめ：今回は作らず、かけたときの Lua の `exp_add` で作る。
5. **目印の「物」**（名前を付けた城門などの物）を基準にするのは ⑥ に回してよいか。→ おすすめ：⑥（攻撃の読み替えと一緒）。⑤は地点・区域だけ。
6. **「体力が少ない順」の意味**：割合（`hp_low`）と減った量（`hurt`＝今の回復）の両方を置く。→ おすすめ：両方。エディターの4種では使わない。
7. **召喚物は「兵」として数える**。→ おすすめ：はい。分けたくなったら `roles` に `"summon"` を足す。
8. **最初に使えるまでの時間**：今の兵は開始時の待ちがばらばら（0〜待ち時間）。補助は `first_delay`（既定 0＝すぐ使える）。→ おすすめ：このまま。
9. **Lua をどこでも同じ関数で使う方針**（確認中）：計算の途中で呼ばれる「発動条件」「Luaで選ぶ」では、戦場を読む関数を置けない（計算の途中に割り込むと結果が崩れる）。→ おすすめ：計算の外で動く場所（命中時・かけたとき・ギミック・イベント）では同じ関数、途中で呼ばれる場所は値の表を渡す形、と2つに分ける。
10. **使ったときの見た目**（粒子・光）。→ おすすめ：今回は既存の状態の表示だけ。「発動の粒子」は ⑤c の後に別 Issue。
