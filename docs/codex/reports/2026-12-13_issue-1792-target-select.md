# #1792 攻撃・回復の技を共通の対象選びへ読み替え／ギミックの Lua に select_units（調査と相談）

#1357 の ⑥。Claude Duet 担当。起点 `origin/prototypes-02-09`（69368d36）。

**結論：今回は調べた結果と選択肢だけを書き、作り始めていない。**
①（攻撃・回復の読み替え）を「技のデータで本当に効く形」にするには C++（戦闘の計算の本体）を変える必要があり、
作業の決まり（C++ を変えるなら止めて相談）に当たるため。②（ギミックの Lua）は GDScript だけでできる見込みなので、作り方の案を下に書いた。

ことばの説明
- **対象選び**：#1383 で作った「誰に技をかけるか」を決める共通の部品。基準（どこから）×形（円・扇など）×絞り込み×選び方（全員・近い順など）。
- **読み替え**：今の攻撃・回復の技の動きを、この共通の部品の言葉（`target` の欄）で書き直すこと。
- **照合値**：試験で戦闘を最後まで回したときの結果の指紋（9d4e0516a15f36f1 / cb28a9fe94cc8b20）。動きが少しでも変わると値が変わる。

## 1. 今あるもの（調べた結果）

### 1.1 共通の対象選び（#1383、PR #1391 #1396 #1400）
- 計算は C++ の1か所：`native/core/battle_core.cpp` の `Battle::select_targets`（基準点は `target_base_point`）。
- データ：技の `target` 欄（`scripts/combat_skill.gd` の `TARGET_KEYS`）。**`target` は補助の技（`ally_buff`）だけで有効**で、
  攻撃・回復の技に付けると `valid()` が偽（仕様 `BATTLE-TARGET-SELECT.md` §1.2）。
- 基準：`self`・`person`・`mark`（地点・区域）が使える。`target`（狙っている相手）・`impact`（着弾した地点）は
  「攻撃の読み替え用に予約」（`TARGET_BASES_RESERVED`）。C++ でも `TB_IMPACT` は `target_base_point` が常に偽を返す
  （コメント「TB_IMPACT は攻撃の読み替え（⑥）で使う」）。
- 目印：地図の地点・区域を名前の文字順に `add_target_mark` で登録（`battle_sim.gd` の `_register_target_marks`）。
  **名前付きの「物」（城門など）は目印になっていない**（仕様 §9-5 で ⑥ に回すと決めたもの）。
- Lua：技の命中時・かけたときの Lua に `select_units{...}`（`battle_sim.gd` の `_script_select_units` → C++ `select_for_script`）。
  `unit_*` は `_unit_read` が読む。

### 1.2 攻撃・回復の技の今の対象の決め方
すべて C++ の中で決まり、`target` 欄も `select_targets` も通っていない。
- **攻撃の相手探し**：`Battle::nearest_enemy`。体の縁どうしの距離が一番近い敵。ただし
  「建物は城門など一部だけ（`auto_target`）か命令されたとき」「歩く近接は同じ地続きの場所だけ（`same_region`）」
  「狙われない状態の敵は除く」「部隊のつなぎ紐の範囲（`leash_allows`）」「弾の技は生きている相手だけ」などの決まりがある。
  共通の対象選びの絞り込みには、この多くが無い。
- **範囲の当たり**（`area_burst`・`impact_splash` など）：`resolve_area_impact` が中心と半径で当て、味方の巻き込みは `splash_hits`（`friendly_fire`）。
  中心＝着弾した地点。これが「`base: impact` ＋ 円 ＋ 敵 ＋ 全員」に当たる。
- **回復**（`ally_heal`）：`resolve_ally_heals`。傷の一番大きい味方1人（同じなら縁どうしの隙間が小さい方、さらに番号の小さい方）。
  「傷の無い人は選ばない」「射程は**使う人の体の半径も足した**隙間で測る」が、共通の `pick: "hurt"` とは少し違う
  （`hurt` は傷の無い人も候補に残り、円は相手の体の半径だけを足す）。
- 技の種類は攻撃だけで 8 種（`ON_HIT_KINDS`：槍・追尾弾・貫通弾・光線・跳ね弾・連鎖弾・範囲・設置）＋回復＋補助＋召喚。

### 1.3 ギミック（台本）の Lua
- ギミックで Lua を書ける所は **開始条件（`trigger.lua`）の1か所だけ**（`scripts/gimmick_trigger.gd`、`gimmick_runner.gd` が評価）。
  ギミックの「動作」側に Lua は無い。なので ② は **開始条件だけ** が対象になる。
- #1762 で入ったもの：`unit_hp`・`unit_max_hp`・`unit_alive`・`unit_side`・`unit_distance`・`unit_distance_to`、`find_persons`・`person_get`・`person_units` など。
  読む先は `battle_sim.gd` の `battle_query_read`。
- 足りないもの：`select_units`、`unit_is_leader`・`unit_is_building`・`unit_person`・`unit_origin`・`unit_is_copy`・`unit_type`・`unit_pos`・`unit_has_status`・`unit_stat`
  （どれも `_unit_read` は既に読めるので、`battle_query_read` の通り道と Lua の関数を足すだけ）。
- 開始条件は何度も評価されるので乱数は禁止（`pick_random` の選ぶ呼び方・`random_int` は「ここでは乱数を使えません」）。
  `select_units` の `pick = "random"` は戦闘の乱数を引くので、同じく禁止にする必要がある（引くと戦闘の結果が変わる）。

## 2. ① 読み替えに要るもの
issue の合格「読み替えた形で、着弾した地点・目印の物を対象にする例が試験で動く」を **技のデータ（`target` 欄）で本当に効く形** にするには：
1. 着弾した地点：C++ の範囲の当たり（`resolve_area_impact`）から、その中心を基準点として `select_targets` を呼ぶ道が要る。
   今の `select_for_script` は基準点を受け取れず、`TB_IMPACT` は常に偽。→ **C++ の変更**。
2. 攻撃・回復の技が `target` を読むこと自体が C++ の型（`UnitType`）の使い方の変更。→ **C++ の変更**＋ .so/.dll の作り直し。
3. 回復を `hurt` で「今と同じ人」にするには、「傷の無い人を除く」「使う人の体の半径も足す」の2点を共通の部品に足す必要がある。→ **C++ の変更**。
4. 攻撃の相手探し（`nearest_enemy`）を共通の部品で書き直すのは、上の決まりを全部絞り込みに足すことになり、**大きな作り直し**（照合値が動く危険も大きい）。
5. 目印の「物」：地図の物の位置を点の目印として登録するのは GDScript だけでできる（`map.object_by_event_name` で物を探し、`add_target_mark(0, …)`）。

## 3. 選択肢

### 案A：C++ を小さく変える（範囲の当たりと回復だけ読み替え）【おすすめ】
- 攻撃の相手探しは今のまま（読み替え表では「`base: target` ＝ 今の相手探し」と書くだけ）。
- 範囲の当たり・回復に、**`target` 欄があるときだけ** `select_targets` を使う道を足す（欄が無い技は今の道のまま → 照合値は変わらない）。
  - `TB_IMPACT`：範囲の当たりの中心を基準点として渡す（`select_targets` の引数は既にあるので、呼ぶ所を足すだけ）。
  - 回復用に「傷の無い人を除く」「使う人の体の半径も足す」を `TargetSpec` に足すか、`pick: "hurt"` の決まりに入れる（相談）。
  - 目印の「物」は GDScript で点の目印として登録（`base: "object"`、`base_object: 名前`）。
- C++（`battle_core.*`・`battle_native.*`）、Linux .so と Windows .dll の作り直し、作者に Windows での起動確認のお願いが要る。
  途中保存は型・目印を保存しない作りなので、版は上げずに済む見込み。
- 理由：#1383 の作者の決定（「C++ に1つ作り、今の攻撃・回復は後で読み替え」）と、C++ に予約済みの `TB_IMPACT` に合う。作業の大きさは中くらい。

### 案B：GDScript だけ（Lua からだけ使える形）
- 技の当たり方は変えない。代わりに
  - `CombatSkill.implied_target(skill)`：今の技を共通の言葉で書いた「読み替え表」を返す関数（説明・エディター・試験用。戦闘には効かない）。
  - 命中時の Lua の `select_units` に `base = "impact"`（この当たりの着弾した地点）と `base = "object"`（名前付きの物）を足す。
    着弾した地点は、その場で点の目印を C++ に足して使う（C++ は途中でも目印を足せる。保存はしない）。
- C++ を変えない。ただし「技の `target` 欄で攻撃の当たり方を変えられる」わけではないので、issue の「読み替え」としては弱い。
  目印がその場で増えていく（同じ点は使い回す）点も少し不格好。

### 案C：② だけ先に進め、① は案A か案B を作者が選んでから
- ② は GDScript だけで閉じる（下の §4）。①と同じファイル（`battle_sim.gd`・`lua_author_reference.gd`）に触るので、同時に別 PR にはしない方がよい。

**おすすめ：案C で ② を先に作り、① は案A（範囲の当たりと回復だけ、C++ を小さく変える）。**
案B は「Lua から着弾点・物の周りを選べれば足りる」という意図だった場合の安い代わり。

## 4. ② の作り方の案（GDScript だけ）
- 場所：`scripts/gimmick_trigger.gd`（開始条件の Lua）、`scripts/battle_sim.gd`（`battle_query_read` に通り道を足す、`_target_by_script` の判定にギミックの開始条件の本文も含める）、
  `scripts/strategy/lua_author_reference.gd`（`gimmick` の行）、新しい試験。
- 足す関数：§1.3 の足りない `unit_*` と `select_units`。読むだけ・名前と誤りの文は技の Lua と同じ。
- `select_units` の決め事（後で変えやすい方を選ぶ）：
  - ギミックには「使う人（自分）」がいない。`base = "self"`・`"target"`・`"impact"` は誤りにする。
  - 基準は `base = "unit"`＋`base_unit`（技の Lua と同じ。味方・敵はその人から見た向き）、`"mark"`、`"person"`。
    `mark`・`person` のときの「味方・敵」をどちらの陣営から見るかが決まらないので、ギミック用に `team = 0/1` を足すか、
    `mark`・`person` では `side = "both"` だけにするかを決める必要がある（**作者に相談したい点**。おすすめは `team` を足す。開始条件の他の関数も陣営の番号で書くため）。
  - 円・扇では `radius` を必須にする（技の届く距離が無いため）。`skip_affected`（この技の状態）は誤り。
  - `pick = "random"` は「ここでは乱数を使えません」（候補が足りて乱数を引かない場合も含めて常に誤り。決まりが簡単なので）。`pick = "lua"` は技の Lua と同じく誤り。
- 途中から再開：開始条件は読むだけで乱数も引かないので、F5 の再開で同じ結果になる見込み。試験で確かめる。
- 目印と人材の番号は、開始条件に `select_units` があるときにも登録する（今は命中時の Lua に `select_units` があるときだけ）。

## 5. 試験
作り始めていないので、試験は回していない（照合値も変わる変更をしていない）。

## 6. 作者に決めてほしいこと
1. ① を案A（C++ を小さく変える）・案B（GDScript だけ、Lua からだけ）のどちらにするか。
2. 案A のとき、回復の「傷の無い人を除く・使う人の体の半径も足す」を、新しい欄にするか `hurt` の決まりに入れるか。
3. ② の `select_units` で、地点・人材を基準にしたときの味方・敵を `team = 0/1` で決めるか（おすすめ）、`side = "both"` だけにするか。
