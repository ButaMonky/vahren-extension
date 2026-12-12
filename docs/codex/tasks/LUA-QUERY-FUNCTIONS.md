# LUA-QUERY-FUNCTIONS：探す関数・配列の小関数・人材を読む関数（戦略と戦闘）

- 元の要望：作者 2026-12-12。Issue は作成時に記入し、#228・#639 に記録する。
- 作者の方針（変えない。**作者決定 2026-12-12**「いきなり仕様にせず自由度を高く」）：
  1. 「ゲームにいる人材からランダムで選ぶ」を召喚などに**作り込まない**。人材を参照する関数を作り、組み合わせて使う。
  2. 「**条件を引数として渡すと人材 ID の配列が返る関数**」は必ず作る。戦闘中だけでなく戦略画面でも使う（雇用するとき・雇える一覧をパネルに出すとき・アイテムを使う先を表にするとき・雇用の並び順を直すとき）。戦闘と戦略で要る関数が違ってよい。
  3. 関数の `( )` に関数を入れられる（Lua の高階関数）。召喚は配列を入れても動く、のように**組み合わせ**で作る。
- 関係する仕様：[BATTLE-HOOKS.md](BATTLE-HOOKS.md)（合図。段階 H）・[BATTLE-SUMMON-SKILLS.md](BATTLE-SUMMON-SKILLS.md)（召喚・付与。段階 S）。**3本の段階の順番は §11 にまとめる**。原作の関数との対応は §10（ほかの2本はここを参照する）。
- 起点：`prototypes-02-09`。段階ごとに 1 Issue・1 PR（§12）。設計時の HEAD は `3c0398da`（行番号はこの時点）。
- **触らないファイル（全段階）**：`scripts/strategy/scenario_event_editor.gd`・`scenario_event.gd`・`scenario_event_view.gd`・`cutscene_editor.gd`・`strategy_map_editor.gd`、`scripts/event_runner.gd`（イベント側は Codex が作業中。章の Lua へつなぐのは **Codex の後**の段階 Q7）、`SConstruct`、既存の合格試験の期待値（§13 で明記した件数の更新を除く）。
- §16 の相談点は作者の返事待ち。おすすめ案で書いてある。**Q3 は §16-9・§16-10 の返事が来てから始める**。Q1・Q2 は返事で変わらない。

## 用語（初心者向け）
- **配列**：Lua の `{"a", "b", "c"}` のような、1番から順に並んだ表。人材 ID やユニット番号の一覧はいつも配列で受け渡す。
- **高階関数**：関数を引数に取る関数。例 `filter(ids, function(id) return person_get(id, "level") >= 10 end)`。`function(id) ... end` の部分が「渡す関数」。
- **探す関数**：条件の表を渡すと、当てはまる人材 ID（またはユニット番号）の**配列**を返す関数（`find_persons`・今ある `select_units`）。
- **読む関数**：値を読むだけで、ゲームの中身を変えない関数（`person_get` など）。書き換える関数は別の名前・別の仕様にする。
- **呼び所**：ゲームの中で Lua が動く場所（技の命中時・合図・章の条件・人材登用の一覧 など）。
- **決まった乱数**：同じ種なら同じ並びが出る乱数。戦闘は C++ の戦闘の乱数（`Rng`）、戦略は `core.gd` の種から作る（§6）。
- **安定した並べ替え**：同じ値どうしは元の順番を保つ並べ替え。結果が辞書の並び順などに左右されないようにするため。

## 0. 今の作り（2026-12-12 調査、HEAD 3c0398da）

### 0.1 Lua が動いている所
| 呼び所 | ファイル | 中身 | 命令数の上限 |
|---|---|---|---|
| 技の命中時・かけたとき・印・戻る直前（合図 H1 から「合図」も） | `scripts/skill_hit_lua.gd`（1つの VM） | `unit_*`（`unit_hp`・`unit_max_hp`・`unit_side`・`unit_person`・`unit_type`・`unit_alive`・`unit_is_leader`・`unit_is_building`・`unit_pos`・`unit_distance`・`unit_has_status`）・`same_side`・`select_units{...}`（:228、欄は :187 `SELECT_KEYS`：`base`・`shape`（`circle`/`fan`/`line`/`area`/`all`）・`side`・`in_area`・`roles`・`persons`・`unit_types`・`hp_below`・`pick`（`all`/`nearest`/`hp_low`/`hurt`/`random`）・`count` ほか）・経験値・状態・印・巻き戻しの要求 | 10000（:343） |
| 発動条件・周期・Luaで選ぶ | `skill_cast_lua.gd`・`effect_period_lua.gd`・`target_pick_lua.gd` | 刻みの中で動く。この仕様では触らない（発動条件には BATTLE-SUMMON-SKILLS の S2 が `summon_count` だけ足す） | — |
| ギミックの開始条件 | `scripts/gimmick_trigger.gd` | `unit_count(team)`・`units_in_area(team)`・`battle_tick`・`battle_seconds`・`battle_person_state(id)`・`battle_person_in_area`・`battle_person_level`・`chapter_value` ほか | 10000（:65） |
| 章の条件・章の変更（戦略） | `scripts/strategy/scenario_event.gd`（**触らない**）の `_evaluate_lua`（:787） | 毎回 VM を作り、戦略の値を辞書（facts）で渡す。`person_level`・`person_faction` など人材を1人ずつ読む関数はあるが、**一覧を返す関数は無い** | 10000（:303） |
| 地形 | `terrain_lua.gd` | 今回は触らない | — |

- 戦略の画面・CPU の雇用には **Lua の呼び所が無い**。
  - 人材登用の一覧：`strategy_main.gd` `_open_recruit`（:1938）が `core.persons_in(拠点, "")` をそのまま並べる（並びは `core.person_order`）。ボタンの有効・無効も `persons_in`（:598）。CPU も `core.gd` :2686 で同じ `persons_in` の順に雇う。
  - 兵の補充の一覧：`strategy_main.gd` `_open_hire`（:1919）が `core.hire_types(勢力)`（:1978、兵種 ID の**名前順**）を並べ、`core.can_hire_type`（:1991）で可否を出す。CPU は :2699 で同じ関数。
  - アイテム：戦略に**アイテムの仕組みが無い**（`equipment_defs` の装備の補正だけ）。「アイテムを使う先の表」は、アイテムの仕様ができたときに同じ関数を使う（§9）。
- 人材の並び：`core.person_order`（作品の並び＝保存の並び）。`core.persons` は辞書なので、**並びは必ず `person_order` から取る**。
- 人材の欄（作品の初期値）：`id`・`name`・`faction`・`base`・`leader`（隊長の兵種）・`troop`・`troops`・`level`・`skills`（内政の技）・`cost`。ほかに `battle_skill`・`alive`（無ければ生きている）・`acted`・`exp`・`battle_bonuses` など。勢力の主は勢力の `leader_person`。
- 戦略の乱数：`core.rng`（`RandomNumberGenerator`、種と状態を保存。:28・:1348）。
- 戦闘の乱数：C++ の `Rng`（PCG32）。`select_units{pick = "random"}` は C++ の `select_for_script` の中で使う。Lua から1つ引く関数は無い（BATTLE-SUMMON-SKILLS の SA で `rng_index(count)` を足す予定）。
- 戦闘は戦略の人材一覧を持っていない（`strategy_battle.gd` :55〜 で出撃する人材の部隊だけ作る）。人材 ID → ユニットは `battle_sim.gd` `_battle_person_slots`、ユニット → 人材 ID は `_unit_person_id`（:2699、出撃枠の本人の隊長だけ）。
- 残り時間：`battle_sim.gd` `remaining_seconds()`（:325）・`time_limit_ticks()`（:312、制限なしは 0 以下）。
- 戦闘の途中保存（`active_battle_save.gd`）は `stage` ごと保存しているので、`stage` に足した欄は保存・再開で残る。

## 1. 考え方
1. **探す → 配列 → 小関数で絞る・並べる・選ぶ → 使う関数に渡す**。使う関数（`summon_person`・`watch`・`status_apply` など）は**配列をそのまま受け取る**。
   ```lua
   -- 使い手の勢力の、この戦闘に出ていない Lv10 以上の人材から2人を呼ぶ
   local me = unit_person(hit_attacker())
   local ids = find_persons{faction = person_get(me, "faction"), in_battle = false, level_min = 10}
   summon_person{person = pick_random(ids, 2), place = "caster", seconds = 60}
   ```
2. 探す・読む関数は**読むだけ**。書き換えは今ある要求の関数と、各仕様の新しい関数（`skill_grant` など）だけが行う。
3. 並びはいつも決まっている：人材は `person_order`、ユニットは番号の小さい順。並べ替えは**安定**。乱数は §6 の決まった乱数だけ。
4. 戦略と戦闘で関数の名前と条件の表の形をそろえる（`find_persons`・`person_get`）。戦闘にしか無いもの（ユニット番号・`select_units`・`person_units`）は戦闘だけに置く。
5. 作者の関数（`where`・`filter` の関数など）は、その Lua を動かしている呼び所の命令数の上限の中で動く。並べ替え・重複の除き・乱数で選ぶ処理そのものは GDScript 側で行い、命令数を使わない（§2.2）。

## 2. 配列の小関数（段階 Q1。戦略・戦闘で共通）

### 2.1 関数
| 関数 | 形 | 返す値・決まり |
|---|---|---|
| `pick_random(list, n)` | `n` は 0 以上の整数（省略 1） | `list` から重ならないように `n` 個を選んだ**新しい配列**（選んだ順）。`n >= #list` なら `list` の写しを元の順で返し、**乱数を引かない**。それ以外は部分的なフィッシャー–イェーツ（`i` 番目に `i + rand_index(#list − i + 1)` を入れ替える）。乱数は §6 |
| `random_int(a, b)` | 整数 `a <= b` | `a`〜`b` の整数1つ（§6 の乱数）。`a > b` は誤り |
| `take(list, n)` | `n` は 0 以上の整数 | 先頭から `n` 個の新しい配列 |
| `filter(list, fn)` | `fn(要素)` | `fn` が真（`nil`・`false` 以外）を返した要素だけ、元の順で |
| `sort_by(list, fn, order)` | `fn(要素)` → 数か文字。`order` は `"asc"`（省略）／`"desc"` | `fn` の値で並べた新しい配列。**安定**（同じ値は元の順）。値が `nil`・数と文字の混在・NaN は誤り。文字はバイト順 |
| `count(list, fn)` | `fn` は省略可 | 要素の数。`fn` があれば真を返した数 |
| `contains(list, x)` | — | `x` と `==` で等しい要素があれば true |
| `union(a, b)` | 要素は文字か整数 | `a` の順に重なりを除いて並べ、続けて `b` のうち未出のものを `b` の順で |
| `except(a, b)` | 要素は文字か整数 | `a` の順で、`b` に無いものだけ（`a` の中の重なりはそのまま） |
- どれも引数の配列を**書き換えない**（いつも新しい配列を返す）。
- 配列の決まり：`{...}` で 1 番から隙間なく並んだ表、4096 件まで。違えば誤り「配列 {...} を渡してください（4096件まで）」。`nil` も誤り。
- 誤りは Lua のエラー（その Lua は止まり、呼び所の今の決まりで警告。要求は捨てられる）。
- 名前は「動作」だけの短い名前にする（作者が書く回数が多いため）。今ある関数の名前と重ならないことを Q1 の試験で確かめる（`skill_hit_lua.gd`・`gimmick_trigger.gd` の api の名前）。

### 2.2 作り
- 新規 `scripts/lua_list_lib.gd`：
  ```gdscript
  extends RefCounted
  const SOURCE := r"""..."""   # Lua の本文。local api, sort_order, rand_index = ... で受け取り、api に §2.1 の関数を足す
  # 並べ替えの順番だけを返す（安定）。keys は Lua から来た値の配列。誤りなら String。
  static func sort_order(keys: Array, descending: bool) -> Variant   # 1 始まりの番号の配列
  ```
- `sort_by` は Lua の中で `fn` を要素ごとに1回呼んで値を集め、`sort_order` で順番をもらって並べる（Lua の `table.sort` は安定でないので使わない）。`pick_random`・`union`・`except` も重い繰り返しは GDScript 側に渡してよい（結果は §2.1 のとおり）。
- `rand_index(count)` は呼び所ごとに渡す（戦闘は §5.4、戦略は §6）。渡されない呼び所（Q5 のギミック）では `pick_random`（`n < #list` のとき）と `random_int` が誤り「ここでは乱数を使えません」。
- Q1 では既存の VM に入れない（新しいファイルと試験だけ）。入れるのは Q2（戦略）・Q4（技の Lua）・Q5（ギミック）。

## 3. 戦略の探す関数・読む関数（段階 Q2）

### 3.1 `find_persons{...}` → 人材 ID の配列
| 欄 | 値 | 意味（省略＝絞らない。`alive` だけ既定あり） |
|---|---|---|
| `ids` | ID の配列 | この中から（`union`・`except` の結果を渡せる） |
| `faction` | 勢力 ID か、その配列 | その勢力の人材。`""` は在野 |
| `base` | 拠点 ID か、その配列 | その拠点にいる |
| `unit_type` | 兵種 ID か、その配列 | 隊長の兵種（`leader`） |
| `troop` | 兵種 ID か、その配列 | 連れている兵の兵種 |
| `level_min`・`level_max` | 整数 | レベルの範囲（両端を含む） |
| `alive` | `true`（既定）／`false`／`"any"` | 生きている人（`alive` の欄が無ければ生きている）／倒れた人だけ／両方 |
| `employed` | 真偽 | 勢力に仕えている（`faction` が `""` でない）／在野 |
| `in_battle` | 真偽 | **今の戦闘に出ている**。戦略の画面では戦闘の外なので全員 false |
| `has_skill` | 技 ID | 内政の技 `skills` か戦闘の技 `battle_skill`（S6 の後は `battle_passives` も）にある |
| `faction_leader` | 真偽 | 勢力の主（勢力の `leader_person`） |
| `acted` | 真偽 | この手番で行動済み |
| `where` | `function(id) ... end` | 真を返した人だけ |
| `sort` | `"level"`／`"-level"`／`"name"`／`"id"`／`"cost"`／`"-cost"`、または `function(id)` → 数か文字 | 並べ方（`-` は大きい順）。安定。省略は `person_order` の順 |
| `limit` | 1〜4096 | 先頭から何人 |
- 処理の順：表の欄で絞る（GDScript、`person_order` の順）→ `where` → `sort` → `limit`。知らない欄・値の種類の違いは誤り。
- 結果は最大 4096 件（越えたら先頭 4096 件と、1回の実行で1回の警告）。
- 非公開の拠点・眠っている勢力の人材も**含む**（作者の道具なので）。画面に出すかは呼び所の候補の側で決める（§4）。

### 3.2 `person_get(id, key)` → 値（読むだけ）
- 欄：`id`・`name`・`faction`・`base`・`leader`・`troop`・`troops`・`max_troops`（`core.max_troops`）・`level`・`exp`・`battle_skill`・`skills`（配列）・`cost`・`alive`・`employed`・`acted`・`faction_leader`・`merits`・`trust`・`money`・`contract_months`・`battle_bonuses`（表）・`in_battle`（戦略では false）。
- 表・配列は**写し**を返す（書き換えてもゲームは変わらない）。無い人材 ID は `nil`。知らない欄は誤り。空の表（例：空の `battle_bonuses`）は Lua では配列と辞書を区別できないので空の配列で返る。
- 章の Lua の今の `person_level(id)` などはそのまま残す（Q7 で同じ VM に入れるとき、名前の重なりだけ確かめる）。

### 3.3 置き場所
- 新規 `scripts/person_query.gd`（戦略・戦闘で共通。Godot のノードを使わない純粋な関数）：
  ```gdscript
  # persons は並びの決まった人材の辞書の配列。context は {"in_battle": {id: true}, "leaders": {id: true}, "max_troops": Callable} など
  static func filter(persons: Array, spec: Dictionary, context: Dictionary) -> Variant   # ID の配列、誤りなら String（where・sort・limit は Lua 側）
  static func read(person: Dictionary, key: String, context: Dictionary) -> Variant     # §3.2。知らない欄は null（呼ぶ側が先に known_field(key) で確かめる。String の値の欄と誤りの文を区別できないため）
  static func snapshot(core) -> Array    # 戦闘へ渡す写し（§5.1）。person_order の順
  ```
- 新規 `scripts/strategy/strategy_lua.gd`（戦略の Lua の入れ物）：VM を1つ持ち（`memory_limit` 4MiB、`base`・`debug` だけ、`debug` は命令数の上限のためだけ）、`lua_list_lib.gd`・`find_persons`・`person_get` と、呼び所の関数（§4）を入れる。
  ```gdscript
  # source を動かし、返り値を返す。誤りは {"error": 文}。place は呼び所の名前（乱数の種に使う）。
  func run(core, source: String, place: String, subject: String, extra: Dictionary) -> Variant
  ```
  - 命令数の上限は **100000**（一覧を回すため。今の章の Lua の 10000 は変えない）。本文は 64KiB まで。同じ本文はコンパイルを覚えて使い回す。
  - 書き換える関数は置かない（試験で `set_person_level` などが `nil` であることを確かめる）。

## 4. 戦略の呼び所：人材登用と兵の補充の一覧（段階 Q3。§16-9・§16-10 の返事の後）

### 4.1 データ（作品 scenario の新しい欄。省略可）
```json
"list_rules": {
  "recruit": "local ids = list_candidates()\nreturn sort_by(ids, function(id) return -person_get(id, \"level\") end)",
  "hire": "if person_get(list_person(), \"level\") < 10 then return filter(list_candidates(), function(t) return t ~= \"knight\" end) end"
}
```
| 欄 | いつ動く | 候補 `list_candidates()` | 呼び所の関数 |
|---|---|---|---|
| `recruit` | 人材登用の一覧を作るとき（画面・ボタンの有効無効・CPU の登用・`recruit()` の確認） | `core.persons_in(拠点, "")` の ID（今の順） | `list_base()`・`list_faction()`（雇う側） |
| `hire` | 兵の補充の一覧を作るとき（画面・CPU の補充・`can_hire_type` の確認） | `core.hire_types(勢力)`（今の順） | `list_person()`（補充する人材）・`list_faction()` |
- Lua の返り値：配列なら「その順に、その中身だけ」にする（**絞る・並べるだけ**。候補に無い ID は捨て、規則ごとに1回警告。重なりは先のものだけ）。`nil` は今のまま。誤りで止まったら今の一覧のまま、規則ごとに1回警告（`push_warning` と記録の1行）。
- `list_rules` が無い作品は、今と1文字も変わらない動き（`check_strategy` の照合値 `9d4e0516a15f36f1` が変わらない）。
- 作品の読み込みの検査：キーは `recruit`・`hire` だけ、本文は文字で 64KiB まで、空白だけは誤り、文法の誤り（コンパイル）も誤り。
- 保存：作品のデータに入るだけ（独自の作品は今も保存に `scenario` ごと入る）。保存の `version` は 1 のまま。

### 4.2 つなぎ方（`core.gd` に1つずつ）
```gdscript
func recruit_candidates(bid: String, fid: String) -> Array    # persons_in(bid, "") に recruit の規則をかけた人材の配列
func hire_types_for(pid: String) -> Array[String]             # hire_types(勢力) に hire の規則をかけた兵種の配列
```
- `strategy_main.gd`：`_open_recruit` と登用ボタンの有効無効（:598）を `recruit_candidates`、`_open_hire` を `hire_types_for` に替える。
- `core.gd`：CPU の登用（:2686）を `recruit_candidates`、補充の候補（:2699）を `hire_types_for` に。`recruit()` は候補に無い人に「一覧の決まりで登用できません」、`can_hire_type()` は規則で外れた兵種に「一覧の決まりで雇えません」を返す（画面・CPU・Lua の要求が同じ結果になるように）。
- 乱数は §6（同じ手番・同じ呼び所・同じ相手なら同じ結果。`core.rng` を進めない）。
- 編集画面の欄は今回作らない（JSON で書く。作者向けの一覧に例を出す。Q6）。

## 5. 戦闘の探す関数・読む関数（段階 Q4）

### 5.1 戦闘へ渡す人材の写し
- `strategy_battle.gd` が `stage._person_snapshot` を足す：`PersonQuery.snapshot(core)` の結果（`person_order` の順、全人材）。1人の欄は §3.2 のうち `id`・`name`・`faction`・`base`・`leader`・`troop`・`level`・`battle_skill`・`skills`・`cost`・`alive`・`employed`・`faction_leader`・`acted`・`battle_bonuses`。写しを作るための欄（`growth` など）は BATTLE-SUMMON-SKILLS の S3 で足す。
- 欄が無い戦闘（ステージ制など）：この戦闘に出ている人材（出撃枠）だけで、分かる欄から作る。
- 読み込み：配列でない・ID の重なり・欄の型の違いは、写しを使わず（出撃枠だけにする）1戦闘1回警告。
- 大きさ：人材 1000 人で何 KB かを Q4 の試験で表示する（合否ではなく PR に数字を書く）。

### 5.2 関数（技の Lua の VM：命・補・印・戻・合図）
| 関数 | 形 | 中身 |
|---|---|---|
| `find_persons{...}` | §3.1 と同じ欄 | 写しの人材から探す。`in_battle` は出撃枠にいる（生死を問わない）。`level` は出撃していて成長のある戦闘なら戦闘中の値 |
| `person_get(id, key)` | §3.2 と同じ欄＋`state` | `state` は `"alive"`／`"defeated"`／`"withdrawn"`／`"absent"`（ギミックの `battle_person_state` と同じ） |
| `person_units(id)` | — | その人材の**本人の隊長**の生きているユニット番号の配列（番号順。ふつう 0 か 1 件）。`unit_person` の逆 |
| `unit_person(u)` | 今ある | 本人の隊長なら人材 ID（写しは ""。写しは S3 の `unit_origin`） |
| `unit_distance_to(u, x, y)` | `x`・`y` はマス | ユニットの中心と地点の距離（`unit_distance` と同じ測り方）。倒れた人は `nil` |
| `battle_time_left()` | — | 残り秒（`remaining_seconds()`）。制限が無ければ `nil` |
| §2.1 の小関数 | — | `pick_random`・`random_int` は C++ の戦闘の乱数（§5.4） |
- `select_units{persons = find_persons{...}}` のように、探した人材 ID をそのまま今の対象選びに渡せる（今の `persons` の欄）。
- 命令数の上限は今の **10000 のまま**（技の重さを守る）。人材が多い作品では、`where` より先に表の欄で絞る（一覧に書く）。

### 5.3 置き場所
- `battle_sim.gd`：`_skill_hit_read` に `find_persons`・`person_get`・`person_units`・`unit_distance_to`・`battle_time_left`・`rand_index` を足す。写しの人材は `setup` で受け取り、`_person_snapshot_by_id`（ID → 番号）を作る。
- `skill_hit_lua.gd`：api の包み（`select_units` と同じ形）と `LuaListLib.SOURCE` の取り込み。

### 5.4 戦闘の乱数
- `native.rng_index(count)`（BATTLE-SUMMON-SKILLS の SA で足す。戦闘の `Rng` から 0〜count−1。count <= 0 なら -1 で乱数を引かない）。Lua は刻みの外で決まった順に動くので、同じ種なら同じ結果。
- 乱数を使う関数を呼んだときだけ戦闘の乱数が進む。使わない戦闘の照合値は変わらない。
- 古い戦闘ライブラリ（`has_method("rng_index")` が偽）では、乱数を使う呼び方だけ誤り「戦闘ライブラリが古いため乱数を使えません」。

## 6. 戦略の乱数（§16-10）
- `core.rng` を**進めない**。呼ぶたびに使い捨ての `RandomNumberGenerator` を作り、種は `hash([core.seed_value, core.round_no, core.turn_index, 呼び所の名前, 相手の ID, 同じ実行の中で何回目か])` にする。
- 同じ手番・同じ呼び所・同じ相手なら、画面を何度開いても同じ結果（一覧が開くたびに変わらない）。次の手番で変わる。作者の下見でも本番と同じ。
- 理由：一覧は画面を開くたび・CPU の確認のたびに何度も動くので、本線の乱数を進めると、画面を開いただけで戦争の結果などが変わってしまう。

## 7. ギミックの開始条件へ（段階 Q5）
- `gimmick_trigger.gd` の api に、§2.1 の小関数（乱数なし）・`find_persons`・`person_get`・`person_units`・`unit_hp`・`unit_max_hp`・`unit_alive`・`unit_side`・`unit_distance`・`unit_distance_to`・`battle_time_left` を足す（読むだけ）。
- 乱数は置かない（開始条件は何度も評価されるため、乱数を進めると戦闘の流れが評価の回数で変わる）。
- `unit_side` は陣営の番号をそのまま返す（0 青・1 赤・2 中立。中立は BATTLE-SUMMON-SKILLS §1.3 の召喚物と地図の team 2 の物）。今の `unit_count(team)` は 0・1 だけのまま。
- `battle_sim.gd` から読み取りの Callable を1つ渡す（今の `person_lookup` などと同じ渡し方）。命令数の上限 10000 は変えない。

## 8. 作者向けの一覧（段階 Q6）
- `lua_author_reference.gd`：`CONTEXTS` に `"list": "一覧の決まり"`、`EXAMPLES` に §2.1・§3・§5.2 の関数と、例「レベルの高い順に登用の一覧を並べる」「使い手の勢力の人材から2人を呼ぶ（S3 の後に動く）」「Lv10 未満は騎士を雇えない」「敵の残りが3人以下なら」。
- 「どの呼び所で何が使えるか」の表（技の Lua・ギミック・一覧の決まり・章の Lua（Q7 の後））。

## 9. 後の段階（今回は仕様を書かない）
- **Q7 章の Lua へつなぐ**：`scenario_event.gd` の `_evaluate_lua` に `lua_list_lib`・`find_persons`・`person_get` を入れる。**Codex のイベントエディター作業の後**・作者の許可の後。乱数は §6（呼び所の名前は章のノード ID）。
- **アイテムを使う先の表**：アイテムの仕組みの仕様を作るとき、`list_rules` に `item_targets` を足し、同じ `list_candidates()`・`find_persons` で作る。

## 10. 原作の関数との対応（戦闘に関わるもの。2026-12-11 の一覧の × と △）
出典：[2026-12-11_vt-script-function-list.md](../reports/2026-12-11_vt-script-function-list.md)。「今」は 2026-12-12 の HEAD（一覧を作った後に `select_units`・`unit_*` が入ったので、一覧の印と違うものがある）。扱いの「入れる」は3本のどれかの段階で作るもの、「今ある」は新しい関数なしで組めるもの、「入れない」は今回作らないもの。

| 原作の関数（章） | 一覧 | 今 | 扱い | どこで／入れない理由 |
|---|---|---|---|---|
| `addSkill`・`addSkill2`・`removeSkill`（戦闘中、11） | △ | 覚醒で兵種と技をまとめて替えるだけ | 入れる | BATTLE-SUMMON-SKILLS **S5**（`skill_grant`・`skill_remove`・`skill_copy`・`unit_skills`）。ずっと残すのは **S6** |
| `addSkill`・`eraseSkill`（戦略の人材、9） | △ | 章の Lua の `set_person_combat_form`（技は1つを差し替え） | 一部入れる | 戦闘からずっと残す変更は **S6**。章の Lua から足す関数は **Q7**（Codex の後） |
| 部隊の `active = rect/range/time/troop`（11） | △ | ギミックの開始条件＋待機の解除 | 入れる | BATTLE-HOOKS **H2**（区域に入った・触れた）と時限の印で「近づいたら動く」を書ける。待機の解除はギミックにある |
| `eraseTroop`・`removeTroop`（11） | △ | ギミックの撤退 | 一部入れる | 召喚物・写しを倒れた扱いにせず消すのは BATTLE-SUMMON-SKILLS **SA**（`dismiss_unit`）・**S2**（④消えるとき）。ふつうの部隊を Lua で消す関数は入れない（勝ち条件・戦果・人材の生死にかかわる） |
| `getLimit`・`pushLimit`（13・15） | × | 無い | 入れる | **Q4** `battle_time_left()`、ギミックは **Q5** |
| `getDistance`（13） | × | 技の Lua に `unit_distance(a, b)` がある | 入れる | 地点との距離 **Q4** `unit_distance_to(u, x, y)`。ギミックは **Q5** |
| `getLife`（13） | △ | 技の Lua に `unit_hp`・`unit_max_hp` | 入れる | 「○％を切った時」は BATTLE-HOOKS **H2** の合図 `hp_below`。ギミックは **Q5** |
| `rand`・`pushRand`・`pushRand2`（12・15） | △ | 地形の Lua だけ | 入れる | **Q1** `random_int`・`pick_random`。乱数は戦闘 **Q4**（C++ の戦闘の乱数）・戦略 **Q2**（§6） |
| `storeAllTalent`・`storeTalentPower`（15） | × | 無い | 入れる | **Q2** `find_persons{}`（戦闘は **Q4**） |
| `storeUnitOfPower`・`storeUnitOfSpot`・`storeRoamUnitOfSpot`・`storeLeaderOfPower`・`storeLeaderOfSpot`（15） | × | 無い | 入れる | **Q2** `find_persons{faction=}`・`{base=}`・`{employed=false, base=}`（本作の人材はみな隊長なので Leader 版も同じ） |
| `storeMasterOfPower`（15） | × | 無い | 入れる | **Q2** `find_persons{faction=, faction_leader=true}` |
| `storeSpotOfUnit`（15） | △ | 章の Lua の `person_base` | 入れる | **Q2** `person_get(id, "base")`（戦闘でも **Q4**） |
| `storeSkillOfUnit`・`storeClassOfUnit`・`storeBaseClassOfUnit`（15） | △ | `person_unit`・`person_battle_skill`、技の Lua の `unit_type` | 入れる | **Q2** `person_get(id, "leader"/"battle_skill"/"skills")`、戦闘のユニットの技は **S5** `unit_skills` |
| `pushStatus`（15） | △ | 補正分だけ `person_battle_bonus` | 一部入れる | **Q2** `person_get(id, "battle_bonuses")`。戦闘中の能力の合計（型・状態・レベルを合わせた値）は入れない（どの値を返すかの決めが要る。要望が出たら別 Issue） |
| `isTalent`・`isLeader`・`isMaster`・`isRoamer`・`isArbeit`・`isEnable`（12） | △ | `person_faction` などと比べる | 入れる | **Q2** `person_get` の `employed`・`faction_leader`・`contract_months`・`alive` と `find_persons` の条件 |
| `storeAliveUnit`・`storeTodoUnit`・`storeRectUnit`（11・15） | × | 技の Lua の `select_units{shape="all", unit_types=, in_area=}` | 今ある | **Q4** から `count`・`filter`・`pick_random` と組める。ギミックは **Q5**（`find_persons`＋`person_units`） |
| `isSameArmy`（13） | × | 技の Lua の `same_side(u1, u2)` | 今ある | ギミックには置かない（開始条件は陣営の番号で書く `unit_side`、**Q5**） |
| `isAllDead`・`isRedAlive`・`isBlueAlive`（13） | △ | 勝敗は自動。`select_units{shape="all", side=}` | 今ある | `count(select_units{shape = "all", side = "enemy"}) == 0`（**Q4** の `count`。今も `#` で書ける）。ギミックは `unit_count(team)` |
| `getRedCount`・`getBlueCount`（13） | △ | 同上 | 今ある | 同上 |
| `countUnit`（13） | × | `select_units{unit_types=}` | 今ある | 同上 |
| `speedTroop`（11） | △ | 戦闘前の補正だけ | 今ある | 速さの状態（`effect_defs`）を `status_apply` でかければ同じ。新しい関数は作らない |
| `isInterval`（13） | △ | `battle_tick() % n` | 今ある | 印の Lua の中で `timer_set_after` をかけ直せば繰り返せる（BATTLE-REWIND-PARTS B） |
| `resetTime`（11） | × | 無い | 入れない | 戦闘の時計を 0 に戻すと、時限の印・合図の秒数・巻き戻しの時計と食い違う。制限時間はギミックの「残り時間を変更」で足りる |
| `moveTroop`・`moveTroopFix`（11） | △ | ギミックの移動・追従 | 入れない | 部隊の作戦は GDScript の担当で、Lua から命令すると CPU の作戦と取り合いになる。要るならギミックの部品で別 Issue |
| `smoveTroop`・`smoveTroopFix`・`shiftTroop`・`shiftTroop2`（11） | × | 無い | 入れない | 位置を直接動かすと C++ の衝突・足場・高さの決まりを飛ばす |
| `formTroop`（11） | × | 無い | 入れない | 隊形は C++ の隊列の並べ方の変更で、戦闘の計算にかかわる大きな設計。#239 の候補にする |
| `isActive`（13） | × | 無い | 入れない | 「動いているか」は部隊の待機の作り（ギミック）に合わせて意味を決める必要がある。要望が出たら |
| `countSkill`（13） | × | 無い | 入れない | 飛んでいる弾は C++ の中だけにあり、数えるたびに読み取りが重い。要望が出たら |
| `isNowSpot`（13） | × | 無い | 入れない | 章の「戦闘」ノード・拠点ごとの戦場で分けられる。要望が出たら Q4 の続きで `battle_base()` |
| `pushBattleHome`・`pushBattleRect`（15） | × | 無い | 入れない | 守る位置・戦場の広さは地図の「地点・区域」に名前を付けて使う（`select_units{in_area=}`） |
| `storeMemberOfUnit`（15） | × | 無い | 入れない | 部下（陪臣）の仕組みが無い |
| `storeRaceOfUnit`・`changeRace`（9・15） | × | 無い | 入れない | 種族の仕組みが無い |
| `isDungeon`・`getClearFloor`・`openGoal`・`closeGoal`（11・13） | × | 無い | 入れない | ダンジョンが無い |
| `storeAllPower`・`storeAllSpot`・`storeNextSpot` ほか勢力・拠点の一覧（15） | × | 無い | 入れない（この3本では） | 戦闘と人材の探す関数を先に作る。要るなら同じ形の `find_factions`・`find_bases` を別 Issue で |

- 数：**入れる 15 行**（うち一部だけ 3 行）、**今ある 7 行**（新しい関数なしで組める。ギミックへは Q5）、**入れない 12 行**。

## 11. 3本の段階の順番（まとめ）
段階の記号：H＝BATTLE-HOOKS、S＝BATTLE-SUMMON-SKILLS、Q＝この仕様。同じ列の中は**1つずつ順に**（同じファイルを触るため）。違う列はファイルが分かれているので並べてよい（列の間の依存は矢印の右に書く）。

| 列 | 触る主なファイル | 順番 |
|---|---|---|
| ア 戦闘の本体 | `battle_sim.gd`・`skill_hit_lua.gd`（S2 は `skill_cast_lua.gd`・`effect_data.gd`・`battle_growth.gd` も。H3・S4 の `effect_data.gd` と同じ列で順に行う） | 巻き戻しの部品 C（#1476）→ D → **H1 → H2 → H3 → H4 → Q4 → S1 → S2 → S3 → S4 → S5 → Q5 → S6** |
| イ C++ | `native/core/`・`native/godot/`・`bin/` | **HA → SA**（HA は H1 と並べてよい。H3 は HA の後。Q4 と S1 以降は SA の後） |
| ウ Lua の部品・戦略 | 新規 `lua_list_lib.gd`・`person_query.gd`・`strategy_lua.gd`、`core.gd`・`strategy_main.gd` | **Q1 → Q2 → Q3**（Q1 は今すぐ始めてよい。Q4 は Q1・Q2 の後。S6 は `core.gd` を触るので Q3 の後） |
| エ 一覧・エディター・見本 | `lua_author_reference.gd`・`combat_skill_editor.gd`・`b04_skill_sample` | 巻き戻しの部品 E1・E2 → **H5 → Q6 → S7**（H5 は H4 の後、Q6 は Q4 の後、S7 は S5（人材の画面は S6）の後） |
| 後で | イベント側・章の Lua | **H6・Q7**（Codex のイベントエディター作業の後・作者の許可） |
- S6 は作者の返事（§16-1・§16-4・§16-6）待ち。列アは S5 → Q5 まで返事なしで進められ、S6 は返事の後（S7 の人材の画面の部分も S6 の後）。
- 探す関数の戦闘側（Q4）は、召喚で人材を呼ぶ S3 より前（S3 は Q4 の `_person_snapshot` と `find_persons` を使う）。

## 12. 段階（1 Issue・1 PR ずつ）と触るファイル
| 段階 | 目的 | 作業ブランチ（例） | 触るファイル（scope） | 依存 | 担当の目安 |
|---|---|---|---|---|---|
| Q1 配列の小関数 | §2 | `claude/query-1-list-lib` | 新規 `scripts/lua_list_lib.gd`・新規 `tests/check_lua_list_lib.gd` | なし（今すぐ。ほかの段階と並べてよい） | implementer |
| Q2 戦略の探す・読む関数 | §3・§6 | `claude/query-2-persons` | 新規 `scripts/person_query.gd`・新規 `scripts/strategy/strategy_lua.gd`・新規 `tests/check_person_query.gd`・新規 `tests/check_strategy_lua_host.gd` | Q1 | implementer |
| Q3 登用と補充の一覧の決まり | §4 | `claude/query-3-list-rules` | `scripts/strategy/core.gd`（§4.2 の2つの関数・CPU の2か所・`recruit`・`can_hire_type`・作品の読み込みの検査）・`scripts/strategy/strategy_main.gd`（`_open_recruit`・`_open_hire`・:598 の1行）・新規 `tests/check_strategy_list_rules.gd`・新規 `tests/editor_strategy_list_rules.gd` | Q2、**§16-9・§16-10 の返事** | implementer（CPU の結果と照合値は architect が確認） |
| Q4 戦闘の探す・読む関数 | §5 | `claude/query-4-battle` | `scripts/strategy/strategy_battle.gd`（`_person_snapshot` の1か所）・`scripts/battle_sim.gd`・`scripts/skill_hit_lua.gd`・新規 `tests/check_battle_person_query.gd` | H4・SA・Q2 | implementer（乱数の順番は architect が確認） |
| Q5 ギミックの開始条件 | §7 | `claude/query-5-gimmick` | `scripts/gimmick_trigger.gd`・`scripts/battle_sim.gd`（読み取りを渡す1か所）・新規 `tests/check_gimmick_trigger_query.gd` | S5（列アの順） | implementer |
| Q6 作者向けの一覧 | §8 | `claude/query-6-reference` | `scripts/strategy/lua_author_reference.gd`・`tests/editor_lua_author_reference.gd`（件数の更新だけ） | H5・Q4（Q3 の例は Q3 の後に足す。Q3 が後なら Q6 では書かない） | lightweight-worker（定型）。reviewer が例の本文を確認 |
| Q7 章の Lua へ | §9 | 未定 | `scenario_event.gd`（Codex の作業範囲。Codex のイベントエディター作業の後。今回は触らない） | **Codex の作業の後**・作者の許可 | 今回は仕様を書かない |
- 各 PR は reviewer の独立レビューの後、作者または指名された取り込み担当が取り込む。

## 13. 合格試験（headless。入力の試験は `root.push_input` で本物のマウス・キーを流す）

### Q1（`tests/check_lua_list_lib.gd`。素の LuaAPI の VM に `SOURCE` を入れ、決まった列を返す偽の `rand_index` を渡す）
1. `pick_random`：`n >= #list` は元の順の写しで `rand_index` を呼ばない。`n < #list` は重ならない `n` 個、同じ偽の列なら同じ結果。`n = 0` は空。負・小数は誤り。
2. `take`・`filter`・`count`・`contains`・`union`・`except` が §2.1 の順番・重なりの決まりどおり。
3. `sort_by`：同じ値は元の順（安定）、`"desc"`、`nil`・混在・NaN は誤り。
4. 引数の配列が書き換わらない。配列でない表・4097 件・`nil` は誤り。`random_int` の範囲と `a > b` の誤り。
5. 命令数：上限 10000 の下で、700 件の `sort_by(list, function(x) return x end)`・`filter`・`count` が通る（並べ替えの本体は GDScript なので命令数を使わない）。※ 実装（#1535）で実測すると1件あたり約13命令（作者の関数を呼ぶ・並べ直す・配列の確認）で、1000 件は上限 10000 を超えるため 700 件に直した（2026-12-12、親の判断）。技の Lua（上限 10000）で一度に扱えるのは約700件まで。戦略の一覧（上限 100000）は約7000件まで（配列は4096件まで）。
6. `rand_index` を渡さないと、乱数を使う呼び方だけ「ここでは乱数を使えません」。
7. 名前が `skill_hit_lua.gd`・`gimmick_trigger.gd` の今の api と重ならない。

### Q2（`tests/check_person_query.gd`・`tests/check_strategy_lua_host.gd`）
1. 試験用の人材 8 人（在野・倒れた・勢力の主・行動済みを含む）で、§3.1 の欄1つずつと組み合わせの結果。既定は生きている人だけ。並びは `person_order`。
2. `where`・`sort`（文字の指定・関数・安定）・`limit` の順番。知らない欄・値の種類の違いは誤り。4096 件の打ち切りと警告1回。
3. `person_get` の全部の欄。返した表を書き換えても人材は変わらない。無い ID は `nil`、知らない欄は誤り。
4. 入れ物：命令数 100000・メモリ 4MiB を越えると `{"error": ...}`。書き換える関数が無い。
5. 乱数（§6）：同じ手番・呼び所・相手なら同じ結果、手番が変わると変わりうる。何度動かしても `core.rng.state` が変わらない。

### Q3（`tests/check_strategy_list_rules.gd`、headless。`tests/editor_strategy_list_rules.gd`、描画あり・本物の入力）
1. `list_rules` が無い作品：登用・補充の一覧と CPU の行動が今と同じ（`check_strategy` の照合値 `9d4e0516a15f36f1`）。
2. `recruit` でレベルの高い順・1人を外す：画面の一覧の順、外した人の `recruit()` の誤り、CPU がその人を登用しない。登用ボタンは候補が0人なら押せない。
3. `hire` で `list_person()` のレベルにより兵種を外す：画面・`can_hire_type`・CPU がそろう。
4. 候補に無い ID は捨てて規則ごとに警告1回。`nil` は今のまま。誤りで止まると今の一覧と警告1回。
5. 読み込みの検査：知らないキー・64KiB 超え・文法の誤りの作品は読めない（理由の文が出る）。
6. 描画あり：拠点を実クリック →「人材登用」を実クリック → 一覧のボタンの順が規則の順。
7. 計測：人材 200・拠点 60・両方の規則がある作品で、CPU の1巡の増えた時間を表示（合否ではなく PR に数字を書く。目安 50ms 以内。越えたら architect に相談）。

### Q4（`tests/check_battle_person_query.gd`）
1. 戦略の戦闘の `stage._person_snapshot` が `person_order` の順で §5.1 の欄を持つ。同じ人材で、戦闘の `find_persons` と戦略の `find_persons` の結果が同じ（`in_battle`・戦闘中のレベルを除く）。
2. `in_battle`、出撃して戦闘中にレベルが上がった人の `level`、`person_get(id, "state")`。
3. `person_units` と `unit_person` の行き来。倒れた人は入らない。
4. `unit_distance_to`、`battle_time_left`（制限なしは `nil`）。
5. `pick_random`・`random_int`：同じ種で同じ結果。使わない戦闘の照合値が変わらない。古いライブラリでは誤りの文。
6. 戦闘の保存→再開で写しが残る。壊れた写しは出撃枠だけになり警告1回。写しの無いステージ制の戦闘では出撃枠の人材だけが見つかる。
7. 合図の Lua（H4 の後）の中で `watch(filter(select_units{...}, ...), ...)` のように組み合わせられる。
8. 計測：人材 1000 人の写しの大きさ（KB）を表示。

### Q5（`tests/check_gimmick_trigger_query.gd`）
- §7 の関数が開始条件で使え、条件どおりにギミックが始まる。乱数の関数は誤り。命令数 10000 のまま。既存のギミックの試験が変わらない。

### Q6
- `editor_lua_author_reference.gd` の件数の更新と、例の本文が組み立てられる（Lua の文法の検査を通る）。

### 全段階の回帰
`check_skill_hit_lua`・`check_extended_skill_hit_lua`・`check_target_select_lua`・`check_battle_timers`・`check_battle_rewind`・`check_battle_rewind_lua`・`check_battle_checkpoint`・`check_summon_wave`・`check_strategy`（照合値 `9d4e0516a15f36f1` が変わらない）・`check_strategy_authoring`・`check_strategy_command_reasons`・`editor_lua_author_reference`。Q5 はギミックの試験（`check_gimmick*`）も。結果は成功／失敗の数と失敗の抜粋だけを PR に書く。

## 14. 今回作らないもの
- 書き換える関数（人材のレベル・勢力などを変える）を探す関数の側に足すこと（今ある要求の関数と各仕様の関数で行う）。
- 勢力・拠点を探す関数（`find_factions`・`find_bases`。§10 の最後の行）。
- 発動条件・周期・Luaで選ぶ・地形の Lua に探す関数を入れること（刻みの中で動くため。要望が出たら。発動条件の `summon_count` だけは BATTLE-SUMMON-SKILLS の S2 で入れる）。
- 一覧の決まりの編集画面（JSON と一覧の例で書く）。
- 章の Lua へつなぐこと・アイテムの表（§9、Q7 とアイテムの仕様）。

## 15. おすすめで決めた点（作者は後で見直せる）
1. **配列の小関数は戦略・戦闘で同じ1つの Lua の本文**（`lua_list_lib.gd`）。覚えることを減らし、試験を1か所にする。
2. **並べ替え・乱数で選ぶ処理は GDScript 側**（命令数を使わない）。技の Lua の命令数の上限 10000 は変えない。戦略の一覧の入れ物だけ 100000。
3. **find_persons は「表の欄で絞る → where → sort → limit」の順**。速い絞り込みを先にして、作者の関数を呼ぶ回数を減らす。
4. **戦闘へは全人材の軽い写しを渡す**（`_person_snapshot`）。戦闘中に戦略の値を直接は読まない（戦闘を「部隊と地図を渡すと結果が返る」部品のままにするため）。
5. **ギミックの開始条件にも読む関数を入れる（Q5）が、乱数は入れない**。
6. **`person_units` は本人だけ**（写しは S3 の `select_units{origins=}` で探す）。段階が進んでも結果の意味が変わらないようにするため。
7. **一覧の決まりは CPU にも効かせる**（画面と CPU と行動の確認が食い違わないため。§16-9 で確認）。

## 16. 作者に相談したい点（3本まとめて10点。おすすめ付き。おすすめ案で書いてある）
ここに無い相談点（BATTLE-HOOKS §12 の 1・5〜8、BATTLE-SUMMON-SKILLS §15 の 6・9、この仕様の §15）は、おすすめのまま進める。違う考えがあれば教えてほしい。
1. **常に効く技・ずっと残る技の変更の保存の形**（BATTLE-HOOKS §12-2・BATTLE-SUMMON-SKILLS §15-2）：人材に「常に効く技の一覧 `battle_passives`」を足す（おすすめ。古い保存も読める）／変更の記録を持つ／攻撃の技も複数持つ。
2. **倒れた → 本当の姿**（BATTLE-HOOKS §12-4）：「踏みとどまる」状態で倒れる前に止める（おすすめ）／倒れた後に生き返らせる。
3. **兵種（兵全員）にも常に効く技を付けるか**（BATTLE-HOOKS §12-3）：今回は付けない（おすすめ。重さを測ってから）／付ける。
4. **召喚の限度数 ⑨ の「ずっと数える（`forever`）」を誰ごとに持つか**（BATTLE-SUMMON-SKILLS §15-8）：人材・勢力・作品全体に分けて持つ（おすすめ）／人材ごとだけに絞る。※召喚の設定①〜⑨を全部作ること・⑧陣営（味方・敵・中立）・⑨ A＋B＋C・選び方を召喚に作り込まないことは**作者決定 2026-12-12** のため相談から外した。
5. **写しは兵を連れてくるか**（BATTLE-SUMMON-SKILLS §15-5）：隊長1人だけ（おすすめ）／本人と同じ兵も。
6. **ずっと残る技の変更を、倒れた人材にも反映するか**（BATTLE-SUMMON-SKILLS §15-3）：反映する（おすすめ）／生き残ったときだけ。
7. **戦闘中だけの技の付与・変身は、巻き戻しで戻るか**（BATTLE-SUMMON-SKILLS §15-4）：戻る（おすすめ）／戻らない（区切り）。
8. **「狙われない」の効く範囲**（BATTLE-SUMMON-SKILLS §15-7）：狙いから外れ、範囲の技には当たる（おすすめ）／何にも当たらない。
9. **戦略の一覧の決まり（Q3）の範囲**：呼び所は「人材登用」と「兵の補充」の2つ。Lua は候補を**絞る・並べるだけ**（候補に無い人を足せない）。CPU にも効く（おすすめ）／候補に無い人も足せる（例 別の拠点の在野を雇える。雇える条件の設計が要る）／画面の並びだけで CPU には効かない。
10. **戦略の Lua の乱数**：本線の乱数を進めず、種・手番・呼び所から作る（おすすめ。同じ手番なら画面を何度開いても同じ）／本線の乱数 `core.rng` を進める（開くたびに変わり、画面を開いただけで後の結果が変わる）。
