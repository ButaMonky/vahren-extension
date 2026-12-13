# #1792 攻撃・回復の技を共通の対象選びへ読み替え／ギミックの Lua に select_units（調査と相談）

#1357 の ⑥。Claude Duet 担当。起点 `origin/prototypes-02-09`（69368d36）。

**結論（最初の報告）：調べた結果と選択肢だけを書き、作り始めていなかった。**
**追記：作者が案C を選んだので、② だけを作った（§7）。① はまだ残っている。**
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
最初の報告の時点では作り始めていないので、試験は回していない。② の試験は §7.4。

## 6. 作者に決めてほしいこと
1. ① を案A（C++ を小さく変える）・案B（GDScript だけ、Lua からだけ）のどちらにするか。
2. 案A のとき、回復の「傷の無い人を除く・使う人の体の半径も足す」を、新しい欄にするか `hurt` の決まりに入れるか。
3. ② の `select_units` で、地点・人材を基準にしたときの味方・敵を `team = 0/1` で決めるか（おすすめ）、`side = "both"` だけにするか。

## 7. ② を作った（案C。2026-12-13 追記）
作者が案C（② だけ先に作り、① は後で決める）を選んだので、ギミックの開始条件の Lua に `select_units` と足りない `unit_*` を足した。
C++・SConstruct・third_party・照合値には触れていない（GDScript だけ）。

### 7.1 足したもの
- `scripts/gimmick_trigger.gd`（開始条件の Lua）
  - `unit_is_leader`・`unit_is_building`・`unit_person`・`unit_origin`・`unit_is_copy`・`unit_type`・`unit_pos`・`unit_has_status`・`unit_stat`
    （`unit_stat(u, "consti", 属性)`・`unit_stat(u, "custom", 名前)` も）。技の Lua（`skill_hit_lua.gd`）と同じ名前・戻り値・誤りの文。
    範囲外の番号・倒れた人は nil（真偽の関数は false）、戦闘の外では nil・false。
  - `select_units{...}`。欄は技の `select_units` と同じ＋ギミック用の `team`。欄の種類の検査は Lua の中、基準などの決まりは戦闘側。戦闘の外では `{}`。
  - 技の Lua の `unit_skills`（技の持ち方）は今回の一覧に無いので足していない。
- `scripts/battle_sim.gd`
  - `battle_query_read`：上の `unit_*` を `_unit_read` へ、`select_units` を新しい `_gimmick_select_units` へ通す。
  - `_gimmick_select_units`：ギミックの決まりを確かめてから、技の Lua と同じ `_script_select_units`（→ C++ の `select_units`）を使う。
  - `_gimmick_trigger_selects`：開始条件の本文に `select_units` があれば、技の Lua と同じく人材の番号と目印（地図の地点・区域）を登録する
    （`_target_by_script`）。地図の切り替え先の台本も見る。無い戦闘は今まで通り登録しない（途中保存の版も変わらない）。
- `scripts/strategy/lua_author_reference.gd`：ギミックの開始に2件（`select_units` の地点の例と決まり、`unit_pos` などの例）を足し、
  「どこで何が使えるか」と `unit_side` の行の「技の Lua だけ」を直した。技の命中の件数（65）は変わらない。

### 7.2 決めたこと（作者の決定）
- 基準 `self`・`target`・`impact` は誤り（ギミックには技を使う人がいない）。使えるのは `unit`＋`base_unit`、`mark`、`person`。基準を書かないのも誤り。
- 形 `circle`・`fan` には `radius` が必須。`skip_affected` は誤り。
- `pick = "random"` は候補が足りていても常に誤り「ここでは乱数を使えません」（開始条件は何度も評価されるので戦闘の乱数を引かない）。`pick = "lua"` は技の Lua と同じく誤り。
- 味方・敵：ギミック用の `team = 0/1`（どちらの陣営から見た味方・敵か）。`side` が `ally`・`enemy`（省略は `ally`）で `team` が無いと誤り。`side = "both"` は `team` なしで使える。
- 戦闘の外では空・nil（今の関数と同じ）。

### 7.3 作る途中で決めたこと（作者の決定に無かった細かい点）
- `base = "unit"` では、味方・敵は `base_unit` の人から見る（技の Lua と同じ）。ここに `team` を書くのは誤り（どちらから見るかが二重になるため）。
- `base = "mark"`・`"person"` では向きが決まらないので、`shape = "fan"`・`"line"` は誤り（`base = "unit"` ならその人の向きで使える）。
  `include_self` も「自分」がいないので誤り。
- 作り方：`mark`・`person` のときは、陣営 `team` のいちばん小さい番号の兵を「見る人」にして C++ の対象選びを呼ぶ（読むだけで何も残さない）。
  敵を選ぶときは、技が味方に当たらない（`friendly_fire` 0）兵を見る人に選び、念のため結果から `team` の陣営の人を除く。
  「狙われない」状態の人の扱いは技の Lua と同じ（`team` の陣営から見て相手側の、狙われない人は選ばない）。
  `side = "both"` で `team` を書かないときは陣営 0 から見る（違いが出るのは「狙われない」状態の人だけ）。
- 今ある制限（今回は直していない）：目印は戦闘の始めの地図の地点・区域だけで、地図を切り替えた後の新しい地図の地点は目印にならない（技の Lua と同じ）。

### 7.4 試験
- 新しい試験 `tests/check_gimmick_select_units.gd`：成功 43、失敗 0。
  - 「地点『橋』の半径3に、青から見た敵が3人以上」の開始条件：赤4人を橋へ歩かせ、3人目が入った刻み（142）の次の判定（143）で始まる。
  - 途中保存（始まる5刻み前）から読み直して続けても同じ刻み（143）で始まり、戦場と C++ の照合値も同じ。
  - 誤りの文（基準 self・target・impact・無し、radius 無し（円・扇）、skip_affected、pick random（候補が足りる場合も）、pick lua、
    team 無し（enemy・side 省略）、team = 2、base unit に team、地点を基準に扇・線・include_self、欄の値の誤り）。
  - 選んでも誤りでも戦闘の状態（乱数を含む照合値）は変わらない。`unit_*` の値、戦闘の外の空・nil、基準ごとの結果（mark・person・unit・区域）。
- 回帰（下の §7.5）。

### 7.5 回帰
- 照合値：`check_strategy` hash=9d4e0516a15f36f1、`check_determinism` CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20（どちらも変わらない）。
- 頭なし（headless）で 37 本：成功 35 本。失敗 2 本は前からの既知（`check_gimmick_cutscene_order` は試験の文法の誤り、`audit_gimmick_sprite_portability`）。
  主なもの：`check_gimmick_trigger_query` 24/0、`check_gimmick_trigger` 11/0、`check_battle_weather_state` 50/0、`check_battle_checkpoint` 26/0、
  `check_target_select_lua` 35/0、`check_untargetable_status` 30/0、`check_save_additive` 7/0、`check_skill_hit_lua` 39/0、`check_lua_unit_stat` 19/0 ほか、
  名前に select・target・gimmick・lua を含む試験すべて。
- 画面あり（xvfb）で `editor_` の 41 本：成功 34 本。`editor_lua_author_reference` は 27/0。
  失敗 7 本（`editor_combined_battle_lua`・`editor_gimmick_particle_scrub`・`editor_harbor_lua_chapters`・`editor_skill_hit_lua`・
  `editor_strike_hit_lua`・`editor_terrain_lua`・`editor_terrain_lua_effects`）は、変更前の `origin/prototypes-02-09`（d938cc08）でも
  同じ確認が同じように失敗する（試験用の保存枠・子プロセスの環境の問題）ので、今回の変更とは関係ない。

### 7.6 残っていること
- ①（攻撃・回復の読み替え。C++ の変更）は作者が案A・案B を選ぶまで手を付けていない（§6 の 1・2）。
