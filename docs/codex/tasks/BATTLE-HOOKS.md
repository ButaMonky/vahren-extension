# BATTLE-HOOKS：合図（「○○した時に〜する」を作る仕組み）

- 元の要望：作者 2026-12-12（図は作者の共有フォルダ `ui/battle-hooks.png`）。Issue は作成時に記入し、#228・#639 に記録する。
- 作者の決定（変えない。**作者決定 2026-12-12**）：**合図で作る。付け方は技の欄と Lua の両方**。
  1. 見張り続けない。ゲームがその出来事を処理した瞬間に、登録された Lua だけを呼ぶ（何も起きなければ何も動かない）。
  2. 最初の合図：倒れた／敵を倒した／攻撃を受けた／攻撃を当てた／技を使った／体力が○％を切った／状態が付いた・外れた／区域に入った・出た／召喚した／レベルが上がった／**触れた（指定の相手に一定の距離まで近づいた。作者追加）**。
  3. 付け方：技の欄「合図」（常に効く技に「倒れた → この Lua」）と、Lua の `watch(相手, "合図", "名前", {回数, 秒数})`・`unwatch(相手, "名前")`。相手は `select_units` で選ぶ。合図の Lua の中で「誰に・何が・誰から・どれだけ」を読める。
  4. 巻き戻しでも消えない（時限の印と同じ扱い）。1刻みに動かす数に上限。途中保存に入る。
  5. 例：盾役は攻撃を受けると経験値（合図の Lua から経験値を足せる）。
  6. **合図からイベントを呼べる**（特定ユニットが倒れた → 戦闘が一時停止 → 会話イベント → 変身して本当の姿 → 戦闘再開）。今回は「合図から `battle_event("名前")` を要求し、戦闘を止めて外へ知らせ、終わったら再開する入口」だけを作る。イベント側へつなぐのは **Codex のイベントエディター作業の後**（§8 の H6）。
- 起点：`prototypes-02-09`。段階ごとに 1 Issue・1 PR（§8）。設計時の HEAD は `3c0398da`（行番号はこの時点。ずれていたら関数名で探す）。ファイルのパスは `prototypes/09_strategy/` から見た形（`native/core/…`・`scripts/…`）。
- **触らないファイル（全段階）**：`scripts/strategy/scenario_event_editor.gd`・`scenario_event.gd`・`scenario_event_view.gd`・`cutscene_editor.gd`・`strategy_map_editor.gd`、`scripts/event_runner.gd`、`SConstruct`、既存の合格試験の期待値（§9 で明記した件数の更新を除く）。
- §12 の相談点は作者の返事待ち。おすすめ案で書いてあり、別案になっても段階の分け方は変わらないようにしてある。
- 関係する仕様：[BATTLE-SUMMON-SKILLS.md](BATTLE-SUMMON-SKILLS.md)（段階 S）・[LUA-QUERY-FUNCTIONS.md](LUA-QUERY-FUNCTIONS.md)（探す関数・配列の小関数。段階 Q）。**3本の段階の順番は LUA-QUERY-FUNCTIONS §11**、原作の関数との対応（「近づいたら動く」の `active` など）は同 §10。

## 用語（初心者向け）
- **合図**：「倒れた」「攻撃を受けた」など、戦闘の中で起きる出来事の名前。コードの中では `hook`（フック）と書く。**既存の「結果の合図」（ギミックの `result_signal`・章の Lua の `battle_signal(id)`）とは別物**（§12-1）。
- **見張りの登録**：「この人にこの合図が起きたら、この Lua を動かす」という予約。技の欄から自動で付くもの（常に効く）と、Lua の `watch` で付けるものがある。
- **見張られる人**：合図が起きる側（`hook_unit()`）。**見張る人**：登録した人（`watch` を呼んだ Lua の `hit_attacker()`。技の欄なら技の持ち主本人）。
- **常に効く技（パッシブ）**：攻撃の形を変えず、合図と状態だけを持つ技。新しい種類 `passive`（§2.1）。
- **刻み（tick）**：戦闘の計算の1歩。既定で1秒＝30刻み。**C++ の刻み**（`sim.native_tick`）は巻き戻しで戻る時計、**物語の時計**（`sim.tick`）は戻らない時計。
- **要求**：Lua の中では値を貯めるだけにして、Lua が正常に終わった後で戦闘側がまとめて適用するもの（今の `status_apply`・`exp_add`・`timer_set` と同じ仕組み）。

## 0. 今の作り（2026-12-12 調査、HEAD 3c0398da）
- 技の Lua は `scripts/skill_hit_lua.gd` の1つの VM（Lua 5.4.5）。場所（`place`）は `"hit"`（命中時）・`"buff"`（かけたとき）・`"timer"`（印）・`"rewind"`（戻る直前）。技ごとの本文は `battle_sim.gd` の `_register_skill_hit_program(型番号, チャンネル, 本文…)` で登録し、チャンネルは命中 0〜191、`REWIND_LUA_CHANNEL = 256`、`TIMER_LUA_CHANNEL = 257`。
- 時限の印 `scripts/battle_timers.gd`：登録 `{unit, name, at, source, skill, seq}`、上限 256、1刻み 64 件、巻き戻しで戻らない、途中保存の版8。**合図の係はこれと同じ形で作る**。
- 1刻みの流れ（`battle_sim.gd` `_step_battle` :1627）：物語の出来事 → C++ の計算 → `_pull()`・城攻め・景観・耐久物・勝ち条件 → 命中時の Lua（`_apply_skill_hit_lua`）→ 印（`_fire_timers`）→ 経験値のレベル上げ（`growth.read_events`）→ 表示用の出来事。その後 `step()` が巻き戻しの処理（`_rewind_end_of_step`）を行う。
- C++ の出来事（`get_events` の5つ組 [種類, a, b, flags, 値]、`battle_core.h` :561）：`EV_HIT=0`（a が b に当てた、値＝ダメージ）・`EV_DEATH=1`（a が倒れた）・`EV_PROMOTE=2`・`EV_HAZARD=3`・`EV_EFFECT=4`・`EV_HEAL=5`・`EV_BUFF=6`。技の型は `get_event_cast_profiles()`。
  - 「技を使った」を表す出来事は**無い**（攻撃の始まりは `Battle::start_attack` :1116 の1か所、回復は :2434、補助は :2716 で待ち時間を入れ直す）。→ C++ に1つ足す（§5）。
  - 「だれが倒したか」は `EV_DEATH` に無い。成長の係（`battle_growth.gd` :124 `read_events`）は「同じ刻みで最後に当てた人」を使っている。合図も同じ決まりにする。
- 状態：`add_stacks`（`battle_core.cpp` :2945）。続く時間は `expire_tick`（途中保存に入る。範囲の検査は無い）。`duration_sec = 0` は「かけ続けられている間だけ」で、ずっと続く状態は**無い**。状態が付いた・外れたの出来事も**無い**（GDScript が `get_unit_effects(unit)` で読める）。
- 倒れる処理は `Battle::kill`（:3209）に集まっている（攻撃 :2862、Lua の体力 `adjust_hp` :3024、状態の体力 :3137、地形の害 :3368）。
- 変身は既存（`transform_unit`、`battle_sim.gd` `awaken_person` :1576、ギミックの会話トラックの `awakening_*`）。会話で戦闘を止める仕組みも既存（`gimmick_view.gd` の `_dialogue_cues`、`main.gd` :372〜 の `in_dialogue`）。**倒れた人は変身できない**（`transform_unit` は `alive` を求める）。
- 人材の戦闘の技は `battle_skill` の**1つだけ**（`squad_authoring.gd` :19）。常に効く技を別に持つ欄は無い。
- Lua 5.4 では `{回数 = 1}` のような**日本語のキーは書けない**（文法の誤り）。`{["回数"] = 1}` なら書ける。文字列の `"倒れた"` は書ける。
- 巻き戻しの部品の段階 D（`skill_seal`・`unit_damage`、BATTLE-REWIND-PARTS §1.4・§1.5）は**まだ取り込まれていない**（C++ 側の段階 A は取り込み済み）。合図の段階 H1 は D の後（同じファイルを変えるため）。

## 1. 合図の一覧
- Lua とデータでは**日本語の名前と英字の ID のどちらでも書ける**（保存・内部は英字の ID にそろえる）。
- 表の「作る段階」は §8。

| 日本語の名前 | ID | いつ（その刻みに1回） | `hook_unit()` 誰に | `hook_other()` 誰から・相手 | `hook_amount()` どれだけ | `hook_detail()` | 条件の欄 | 作る段階 |
|---|---|---|---|---|---|---|---|---|
| 倒れた | `fallen` | `EV_DEATH` | 倒れた人 | 同じ刻みで最後に当てた人（無ければ nil） | 0 | nil | なし | H1 |
| 敵を倒した | `kill` | 自分が最後に当てた**違う陣営**（陣営の番号が違う。中立 team 2 の召喚物も、青・赤から見て敵、中立から見て青・赤は敵。BATTLE-SUMMON-SKILLS §1.3）の相手が `EV_DEATH` | 倒した人（召喚物ならその召喚物） | 倒れた人 | 1 | nil | なし | H1 |
| 攻撃を受けた | `attacked` | `EV_HIT` の b（Lua の `unit_damage` の行も含む） | 受けた人 | 当てた人 | ダメージ | 当てた技の ID（無ければ ""） | なし | H1 |
| 攻撃を当てた | `hit` | `EV_HIT` の a（同上） | 当てた人 | 受けた人 | ダメージ | 同上 | なし | H1 |
| 召喚した | `summoned` | その刻みに、自分を呼び手とするユニットが出た | 呼んだ人 | 出た部隊の先頭 | 出た数 | 先頭の兵種 ID | なし | H1 |
| レベルが上がった | `level_up` | `growth.level_ups` | 上がった人 | nil | 新しいレベル | nil | なし | H1 |
| 体力が○％を切った | `hp_below` | 前の刻みは ○％以上、この刻みは ○％未満（生きている） | その人 | nil | 今の体力の％ | nil | `percent`（1〜99、必須） | H2 |
| 状態が付いた | `status_added` | 前の刻みに無かった状態が今ある | その人 | nil | 重ね数 | 状態 ID | `status`（省略＝どれでも） | H2 |
| 状態が外れた | `status_removed` | 前の刻みにあった状態が今無い（倒れたときは出さない） | その人 | nil | 0 | 状態 ID | 同上 | H2 |
| 区域に入った | `area_enter` | 前の刻みは外、今は中（マスは `floor(位置)`、`battle_person_in_area` と同じ） | その人 | nil | 0 | 区域名 | `area`（必須） | H2 |
| 区域を出た | `area_exit` | 前の刻みは中、今は外（倒れたときは出さない） | その人 | nil | 0 | 区域名 | 同上 | H2 |
| 触れた | `touch` | 相手との**体の縁どうしの隙間**が `distance` 以下になった（前の刻みは超えていた） | 近づいた人（見張られる人） | 触れた相手 | 隙間（マス） | nil | `distance`（0〜20、既定 0.5）と、相手の指定 `to`／`origin`／`same_origin`／`side`（§2.4） | H2 |
| 技を使った | `cast` | 技（人材の技・技の型）を始めた瞬間（溜めの始まり。連射は1回） | 使った人 | 狙った相手（無ければ nil） | 0 | 技の ID | `skill`（省略＝どれでも） | H3 |
| 踏みとどまった | `endured` | 「踏みとどまる」状態のおかげで倒れずに体力1で残った（§5） | その人 | 最後に当てた人 | 0 | 使った状態 ID | なし | H3 |
| イベントが終わった | `event_done` | §4 の `battle_event` が終わった次の刻み | 要求したときの `hook_unit()` | nil | 0 | イベント名 | `event`（省略＝どれでも） | H4 |

- 「攻撃を受けた・当てた」は、状態の毒・地形の害（`EV_EFFECT`・`EV_HAZARD`）を含めない（§11-3）。回復（`EV_HEAL`）も含めない。
- 倒れた人を見張る登録は、その人の `fallen` を処理した後で外す（`fallen` 自身は1回動く）。

## 2. 付け方

### 2.1 技の欄「合図」`hooks`（常に効く）と、新しい種類 `passive`
```json
"battle_skills": {
  "guard_lesson": {"name": "盾の心得", "kind": "passive",
    "hooks": [{"on": "攻撃を受けた", "lua": "exp_add(hook_unit(), hook_amount() * 0.5)"}]},
  "true_form": {"name": "真の姿", "kind": "passive", "statuses": [{"id": "endure_once"}],
    "hooks": [
      {"on": "踏みとどまった", "times": 1, "lua": "battle_event(\"真の姿\")"},
      {"on": "イベントが終わった", "event": "真の姿", "lua": "-- 変身は BATTLE-SUMMON-SKILLS の transform で書く"}]},
  "possess": {"name": "憑りつき", "kind": "ally_buff", "reach": 6, "cooldown": 10, "status": "possessed",
    "on_hit_lua": "watch(hit_target(), \"倒れた\", \"時戻し\", {times = 1, seconds = 30})",
    "hooks": [{"name": "時戻し", "lua": "-- 周りの敵に timer_set など"}]}
}
```
| 欄 | 意味 | 範囲 |
|---|---|---|
| `kind: "passive"` | 常に効く技。**攻撃の形を変えない**（人材の隊長は兵種の普通の攻撃のまま）。`hooks`・`statuses`（H3）だけを持つ | `reach` 等の攻撃の欄は誤り |
| `hooks` | 合図の一覧（最大 16 件）。**どの種類の技にも**書ける（攻撃の技・補助・回復・召喚・passive） | 配列 |
| `hooks[].on` | 合図（§1 の日本語の名前か ID）。**書いたら常に効く**：技の持ち主が自分を見張る | 省略可 |
| `hooks[].name` | 名前（1〜64 バイト）。`watch` から呼ぶときに使う。同じ技の中で重ならない | `on` が無いときは必須 |
| `hooks[].lua` | 合図の Lua の本文（空白だけは誤り、64KiB 以下） | 必須 |
| `hooks[].times` | 1戦闘で動く回数（0＝何度でも） | 0〜9999、既定 0 |
| `hooks[].seconds` | 戦闘の始まりから何秒の間だけ効くか（0＝ずっと） | 0〜3600、既定 0 |
| 条件の欄 | §1 の「条件の欄」（`percent`・`status`・`area`・`distance`・`to`・`origin`・`same_origin`・`side`・`skill`・`event`） | 合図ごとに使えるものだけ。違う欄は誤り |
| `statuses`（passive だけ、H3） | 常にかかっている状態 `[{"id": 状態ID, "stacks": 1〜16}]`（最大 8 件）。戦闘の始まり（遅れて着いた部隊は着いたとき）に**時間で切れない形**でかける（§5） | 状態 ID は `on_hit_effect_ids()` の条件と同じ |

- 技の持ち主：その技から作った型の隊長（人材の `battle_skill`・覚醒の姿・台本の技の型）。持ち主が変身などで技を失ったら、その技の常に効く合図も動かない（動くかは合図が起きた時の持ち主の型で決める）。
- 兵種（兵全員）に常に効く技を付ける欄は今回作らない（§12-3）。兵種（`unit_defs`）に直接書いた `hooks` は読まない（技の `passive`・`hooks` を写した隊長の型だけが持つ）。
- `CombatSkill.valid()`：上の範囲。`passive` に攻撃・補助の欄（`reach`・`status`・`target`・`on_hit_lua`・弾の欄など）があれば誤り。`passive` は `on_hit_lua`・`timer_lua`・`rewind_lua` を持てない（動く時が無いため）。`hooks` が無い・空の `passive` は誤り（`statuses` だけの passive は H3 から正しい）。

### 2.2 Lua：watch / unwatch
```lua
n = watch(相手, "倒れた", "時戻し", {times = 1, seconds = 30})   -- 受け付けた数を返す
n = watch(select_units{shape = "circle", radius = 4, side = "ally"}, "攻撃を受けた", "盾の経験")
unwatch(相手, "時戻し")                                       -- 外した数を返す
```
- `相手`：ユニット番号、またはユニット番号の配列（`select_units` の結果をそのまま渡せる。LUA-QUERY-FUNCTIONS の Q4 の後は `filter`・`take`・`person_units` などの結果も）。配列は 64 件まで。
- `"合図"`：§1 の名前か ID。`"名前"`：**この Lua を動かしている技**の `hooks` の中の `name`。無い名前はエラー「この技の合図の一覧に「%s」がありません」。
- 4つ目の表（省略可）：`times`（既定 1）・`seconds`（既定 0＝戦闘の終わりまで）と、§1 の条件の欄。日本語のキーも `{["回数"] = 1, ["秒数"] = 30}` の形なら読む（`{回数 = 1}` は Lua 5.4 で書けないため、作者向けの説明は英字のキーで書く。§12-8）。
- `seconds` の時計は **C++ の刻み**（巻き戻しで戻る時計。印と同じ）。`at = C++ の刻み + ceil(秒 × 刻みの速さ)`。
- 同じ `(相手, 技, 名前)` の登録は上書き（回数・時間も新しくなる）。`unwatch` はこの技の `(相手, 名前)` を外す。
- 要求として貯め、Lua が正常に終わった後に書いた順に適用する。`watch` の戻り値は「適用を受け付けた数」（範囲外・倒れた人を除いた数）。
- 呼べる場所：命・補・印・合（合図の Lua）・戻（**消えない要求**として戻った後に適用。`timer_set` と同じ）。発動条件・周期・Luaで選ぶ・ギミックの開始条件には置かない。
- 1回の実行の上限：watch・unwatch の要求 64 件。1戦闘で同時に持てる登録 256 件（技の欄の常に効く合図は数えない）。超えた分は適用時に捨て、1戦闘1回 `push_warning`。
- **効き始め**：`watch` はその刻みの後の出来事から、実質**次の刻みから**効く。同じ刻みの命中の Lua・印の Lua・戻る直前の Lua で初めて付けた見張りには、その刻みの出来事は間に合わない（合図の係を通すかは刻みの始めに決まるため。`tests/check_battle_hooks.gd` で固定）。
- 見張る人が倒れても登録は残る（時限の印と同じ）。見張られる人が倒れたら §1 の最後の決まりで外れる。

### 2.3 合図の Lua で読めるもの（場所 `"hook"`）
| 関数 | 中身 |
|---|---|
| `hook_unit()` | 誰に（見張られる人） |
| `hook_on()` | 何が（合図の ID。例 `"attacked"`） |
| `hook_other()` | 誰から・相手（§1。無ければ nil） |
| `hook_amount()` | どれだけ（§1） |
| `hook_detail()` | 状態 ID・区域名・技 ID・イベント名（§1。無ければ nil） |
| `hook_name()` | 動いている合図の名前（技の欄の `name`。無ければ ""） |
| `hook_watcher()` | 見張る人（技の欄なら持ち主本人） |
| `hit_attacker()`・`hit_target()` | それぞれ見張る人・見張られる人（`select_units` の `base = "self"` と `same_side` をそのまま使えるように）。`hit_damage()` は `hook_amount()` と同じ |
- ほかに使える関数：印の Lua で使えるもの全部（`unit_*`・`select_units`・`status_*`・`exp_*`・`timer_*`・`skill_seal`/`skill_unseal`・`unit_damage`/`unit_heal`・`rewind_save`・`watch`/`unwatch`）と、H4 の `battle_event`。合図の Lua は技の Lua と同じ VM なので、Q4 の後は探す関数・配列の小関数（LUA-QUERY-FUNCTIONS §5.2）、S2 の後は召喚の `summon_unit`・`summon_count`・`summon_limit_add`（BATTLE-SUMMON-SKILLS §6）もそのまま使える。`hook_*` は合図の Lua の外では nil。
- 作者の例（盾役）：`exp_add(hook_unit(), hook_amount() * 0.5)`。

### 2.4 「触れた」の相手の指定
- `to`：ユニット番号（その1人）。`origin`：人材 ID（その人材の本人。BATTLE-SUMMON-SKILLS の写しができた後は写しも）。`same_origin = true`：見張られる人と**同じ人物**の、ほかのユニット。`side`：`"ally"`／`"enemy"`／`"both"`（見張られる人から見た向き。ほかの指定が無いときの既定 `"enemy"`）。
- 指定は1つだけ（`side` は `origin`・`same_origin` と組み合わせてよい）。
- 「同じ人物」を引く関数 `origin_of(unit) -> String` を H2 で `battle_sim.gd` に作る（今は隊長の人材 ID。写しの元は BATTLE-SUMMON-SKILLS の S3 で足す）。
- 1刻みに比べる組の数は、触れたの登録 × 相手の候補で **4096 組まで**（越えた分は番号の小さい順に打ち切り、1戦闘1回警告）。前の刻みに触れていた組を覚えておき、離れたら（隙間が `distance` を超えたら）また触れられる。

## 3. 処理の順番

### 3.1 1刻みの中（`battle_sim.gd`。太字が新しい所）
`_step_battle()`：
1. 物語の出来事・C++ の計算・`_pull()`・城攻め・景観・耐久物・勝ち条件（今と同じ）。
2. 命中時の Lua・かけたときの Lua（今と同じ）。
3. 時限の印（今と同じ）。
4. 経験値のレベル上げ（今と同じ）。
5. **合図（`_fire_hooks`）**：刻みの始めに勝敗が決まっていない、かつ今も `winner == -1` のときだけ。
   1. 起きた合図を**決まった順**に集める：(a) C++ の出来事を `get_events` の順に（1つの `EV_HIT` は「攻撃を受けた」→「攻撃を当てた」、1つの `EV_DEATH` は「倒れた」→「敵を倒した」、H3 から `EV_CAST`・`EV_ENDURE`）、(b) この刻みの Lua の `unit_damage` の行（適用した順）、(c) 召喚した（呼び手の番号の小さい順）、(d) レベルが上がった（`level_ups` の順）、(e) 様子の合図（見張られる人の番号の小さい順。1人の中は 体力 → 状態（状態 ID の順）→ 区域（区域名の順）→ 触れた（相手の番号の順））、(f) イベントが終わった（終わった順）。
   2. 1つの合図ごとに、当てはまる登録を決まった順に並べる：持ち主の常に効く合図（技の欄の順）→ `watch` の登録（`seq` の順）。
   3. 前の刻みから持ち越した分を先に、上の順で **1刻み 64 回まで** Lua を動かす。1回ごとに要求を §3.2 の順で適用する。残りは持ち越し（順番はそのまま。持ち越しは 1024 件まで、越えた分は捨てて1戦闘1回警告）。
   4. **合図の Lua の中で起きた出来事の合図は、次の刻みに回す**（同じ刻みで連鎖しない。§11-4）。
6. 表示用の出来事（今と同じ）。
- 今の「表示も Lua も成長も印も無ければ早く戻る」所（`_step_battle` :1668）に「合図の登録がある・持ち越しがある」を足す。合図が1つも無い戦闘は今と同じ道を通る。
- 回数（`times`）は Lua を動かす時に1減らす。0 になった `watch` の登録は外す。時間（`seconds`）は、動かす時に過ぎていれば動かさずに外す。

### 3.2 1回の Lua の要求を適用する順番
巻き戻しの部品 §2.2 の順（状態 → 体力 → 経験値 → 封印 → 印 → 保存）の後に、**`watch`/`unwatch`（書いた順）** → **`battle_event`（H4）**。

### 3.3 巻き戻しとの関係（BATTLE-REWIND §3.2 の表に足す分）
| 状態 | 扱い | 理由 |
|---|---|---|
| `watch` の登録・回数の残り・常に効く合図の使った回数 | **戻らない** | 作者の決定（時限の印と同じ）。戻る直前の Lua で付けた見張りが戻った後も効く |
| 同じ刻みに倒れて外れた見張り | **戻らない** | 倒れて外れた見張りは、その刻みの終わりに巻き戻しで生き返っても戻らない（戻る直前の Lua で付け直す） |
| 持ち越しの合図 | **捨てる** | 戻る前の時間の出来事なので |
| 様子の合図の「前の刻み」の記録 | 戻った後に**今の状態から取り直す** | 戻った瞬間に「入った」「切った」が誤って出ないように |
| `battle_event` の要求（H4） | **戻らない** | 物語の出来事なので |

## 4. 戦闘のイベントの入口（H4）
```lua
battle_event("真の姿")    -- 戦闘を止めて、外（イベント側）へ「真の姿」を知らせる
```
- 合図の Lua の中だけで使える（ほかの場所には置かない。§11-6）。名前は 1〜64 バイト。1回の実行で1件。
- 適用：その刻みの合図の処理が終わった後、`winner == -1` なら `battle_sim.gd` の列（最大 16 件、通し番号 `seq`）に入れる。勝敗が決まった刻みの要求は捨てる（§12-7）。
- `battle_sim.gd` に足すもの：
  ```gdscript
  signal battle_event_requested(request: Dictionary)   # {"seq", "name", "unit", "watcher", "skill", "origin", "tick"}
  var auto_finish_battle_events := true                # 画面の無い戦闘（おまかせ・試験・戦略の自動戦闘）はすぐ終える
  func battle_event_waiting() -> Dictionary            # 先頭の待っている要求（無ければ {}）
  func finish_battle_event(seq: int) -> bool           # 終わった。次の刻みに「イベントが終わった」の合図
  ```
- `step()` の最後（巻き戻しの処理の後）で、列に新しい要求があれば `battle_event_requested` を出す。`auto_finish_battle_events` が真なら、すぐに `finish_battle_event` まで行う（今ある自動戦闘の流れを止めないため）。
- 待っている間に `step()` が呼ばれたら、進めずに戻る（1戦闘1回警告）。
- `main.gd`（画面のある戦闘）：開始時に `auto_finish_battle_events = false`、`battle_event_requested` をつなぐ。待っている間は会話の時（`in_dialogue`）と同じく刻みを進めない。HUD に「イベント：名前」を出す。**今はイベント側が無いので**、仮の受け手が1フレーム後に `finish_battle_event` を呼び、名前ごとに1回 `push_warning("イベント「%s」はまだイベント側につながっていません。戦闘を続けます。")`。外から受け手を差し込む口 `battle_event_handler: Callable`（`main.gd`）を用意し、差し込まれていれば仮の受け手は使わない。ギミックの会話と同時なら会話が先。
- 途中保存：待っている要求は保存に入り（§6）、読み込んだら `main.gd` がもう一度知らせる。
- 「真の姿」の流れ（作者の例）：倒れる前に止めるため「踏みとどまる」状態（§5、常に効く技の `statuses`）→ 合図「踏みとどまった」で `battle_event("真の姿")` → 戦闘が止まる → （H6 でイベント側の会話）→ 再開 → 合図「イベントが終わった」で変身（BATTLE-SUMMON-SKILLS の `transform`）。倒れた後に生き返らせる方法は取らない（§12-4）。

## 5. C++ の最小の追加（段階 HA）
- 調べた結果、「技を使った」と「踏みとどまる」と「時間で切れない状態」は今の C++ だけではできない（§0）。次の3つだけ足す。
```cpp
// battle_core.h
enum EventType { ..., EV_BUFF = 6, EV_CAST = 7, EV_ENDURE = 8 };
// EV_CAST：a=使った人 b=狙った相手（無ければ -1）cast_profile=技の型。EV_ENDURE：a=踏みとどまった人 b=使った状態の番号
struct UnitType { ... bool notify_cast = false; };     // この型が技を始めたら EV_CAST を出す（途中保存に入れない）
struct EffectDef { ... bool endure = false; };          // 踏みとどまる：倒れる代わりに体力1で残り、この状態が1重減る
constexpr int EXPIRE_NEVER = INT32_MAX;                 // 時間で切れない状態の expire_tick
bool set_unit_type_notify_cast(int type, bool on);
bool apply_effect(int unit, int def, int stacks, bool permanent = false);   // permanent なら expire_tick = EXPIRE_NEVER
```
- `EV_CAST`：`start_attack`（技を始めた所。連射は始めの1回、召喚の数の上限で止まったときは出さない）・`resolve_ally_heals`・`resolve_ally_buffs` の3か所で、型（`profile` があればその型、無ければ本人の型）の `notify_cast` が真のときだけ出す。普通の兵の攻撃では出さない（出来事が増えすぎないため）。
- `endure`：`kill` の**先頭**で、建物でなく生きている人に `endure` の状態があれば（状態の番号の小さい順の最初の1つ）、1重減らし（0 なら外す）、`hp = min(1, max_hp)` にして `EV_ENDURE` を出し、倒さずに戻る。`EV_HIT` の値は元のダメージのまま。`defeat_anchor` も立てない。
- `permanent`：`add_stacks` に引数を足す。重ねがけで `expire_tick = max(…)` のままなので時間で切れない。`remove_effect` では外れる。
- `add_effect_def` の辞書で `"endure"` を読む。`battle_native` に `set_unit_type_notify_cast`・`apply_effect` の4つ目の引数（既定 false）。
- 途中保存（`battle_checkpoint.cpp`）は**変えない**（VERSION 29 のまま）：`expire_tick` は今も保存している。`notify_cast`・`endure` は型と状態の定義なので保存しない（復元時に登録し直す）。
- 古い戦闘ライブラリ（`has_method("set_unit_type_notify_cast")` が偽）では、「技を使った」「踏みとどまった」と常に効く状態を使わず、1戦闘1回警告。
- `SConstruct` は変えない。Linux `.so` と Windows `.dll` を作り直して同梱し、作者に Windows での起動確認を頼む。

## 6. 途中保存（ファイル）
- `capture_checkpoint()` の payload に、**あるときだけ**次を足し、`version` を **9**（その時点の `CHECKPOINT_VERSION` ＋1。今は 8）にする：
  ```gdscript
  payload.hooks = [{"unit": int, "on": String, "name": String, "skill": String, "source": int,
                    "params": Dictionary, "times_left": int, "until": int, "seq": int}, ...]   # seq の順。until 0 = 終わりまで
  payload.hook_seq = int
  payload.hook_used = [[unit, skill, entry_index, used], ...]     # 常に効く合図の使った回数（times のあるものだけ。番号の順）
  payload.hook_queue = [{"on", "unit", "other", "amount", "detail", "reg"}, ...]   # 持ち越し（順番どおり）
  payload.battle_events = [{"seq", "name", "unit", "watcher", "skill", "origin", "tick"}, ...]  # H4
  payload.battle_event_seq = int
  ```
- 読み込みの検査（違えば既存の `_checkpoint_error` で拒否）：版が 9 未満なのに欄がある／件数の上限超え／番号の範囲外／`on` が知らない ID／`skill` が今の戦闘の型に無い／`name` がその技の `hooks` に無い／`params` が §2.1 の範囲外／`seq` の重なり・`hook_seq` 以上。
- 様子の合図の「前の刻み」の記録は保存しない。読み込んだ後に今の状態から取り直す（続けて遊んだときと同じ結果になる。§3.3）。
- 合図の登録も持ち越しも無い戦闘は今の版のまま。今の照合値の試験は変わらない。

## 7. スキルエディター（段階 H5）
- 触るファイル：`scripts/strategy/combat_skill_editor.gd`（「技を追加 ▾」に「常に効く技を追加」、どの技の欄の下にも「合図」の部品を置く数行）、**新規** `scripts/strategy/combat_skill_hooks_panel.gd`（合図の部品）、`scripts/strategy/scenario_effect_editor.gd`（状態に「踏みとどまる（倒れる代わりに1残る）」のチェック）、`scripts/strategy/lua_author_reference.gd`。
- 合図の部品（1行＝1件、最大 16 行）：合図 `OptionButton`（§1 の日本語の名前と「（watch から呼ぶだけ）」）・名前 `LineEdit`・回数 `SpinBox`・秒数 `SpinBox`・条件の欄（合図に合わせて出し分け：％・状態・区域・距離と相手）・「Lua」ボタン（今の `_open_hit_lua` と同じ画面を「合図の Lua」の見出しで使う）・削除。最後に「＋ 合図を足す」。
- 常に効く技の欄：合図の部品と「常にかかる状態」（状態と重ね数の行、最大 8 行。H3 の後）。
- 作者向けの一覧：`CONTEXTS` に `"hook": "合図"`、`EXAMPLES` に `watch`・`unwatch`・`hook_*`・`battle_event` と、§1 の合図の一覧（日本語の名前・ID・読める値）、例「盾の心得」「憑りついた味方が倒れたら」。

## 8. 段階（1 Issue・1 PR ずつ）と触るファイル

| 段階 | 目的 | 作業ブランチ（例） | 触るファイル（scope） | 依存 | 担当の目安 |
|---|---|---|---|---|---|
| HA C++ の最小の追加 | §5 の3つ | `claude/hooks-a-native` | `native/core/battle_core.h`・`battle_core.cpp`・`native/godot/battle_native.h`・`battle_native.cpp`・新規 `native/core_tests/battle_hooks_native_test.cpp`・`bin/` のライブラリ | なし（H1 と並べてよい：ファイルが分かれている） | architect（戦闘の計算）。作者の Windows 起動確認 |
| H1 合図の係と出来事の合図 | §1 の H1 の合図・§2.1（`passive` と `hooks`、`statuses` を除く）・§2.2・§2.3・§3・§6（hooks・hook_seq・hook_used・hook_queue） | `claude/hooks-1-core` | 新規 `scripts/battle_hooks.gd`（`battle_timers.gd` と同じ形の係）・`scripts/battle_sim.gd`・`scripts/skill_hit_lua.gd`・`scripts/combat_skill.gd`（`passive`・`hooks` の検査と型への写し）・新規 `tests/check_battle_hooks.gd` | **巻き戻しの部品 D の取り込み後**（同じファイル） | implementer（処理の順番と途中保存の版は architect が確認） |
| H2 様子の合図 | §1 の H2 の合図・§2.4・`origin_of` | `claude/hooks-2-state` | `scripts/battle_hooks.gd`・`scripts/battle_sim.gd`・新規 `tests/check_battle_hooks_state.gd`・新規 `tests/bench_battle_hooks.gd` | H1 | implementer |
| H3 技を使った・踏みとどまる・常にかかる状態 | §1 の H3 の合図・§2.1 の `statuses`・§5 の GDScript 側 | `claude/hooks-3-cast` | `scripts/battle_sim.gd`・`scripts/battle_hooks.gd`・`scripts/combat_skill.gd`・`scripts/effect_data.gd`（`endure` の欄）・新規 `tests/check_battle_hooks_cast.gd` | HA・H2 | implementer |
| H4 イベントの入口 | §4・合図「イベントが終わった」・§6 の battle_events | `claude/hooks-4-event` | `scripts/battle_sim.gd`・`scripts/battle_hooks.gd`・`scripts/skill_hit_lua.gd`（`battle_event`）・`scripts/main.gd`（待つ間の止め方・仮の受け手・HUD の1行・`battle_event_handler`）・新規 `tests/check_battle_event_entry.gd`・新規 `tests/editor_battle_event_pause.gd` | H3 | implementer |
| H5 エディター・一覧・見本 | §7・見本 | `claude/hooks-5-editor` | §7 のファイル・`data/strategy/b04_skill_sample/scenario.json`（`battle_skills` に見本2件・`effect_defs` に1件だけ。人材には付けない）・新規 `tests/editor_skill_hooks.gd`・新規 `tests/check_hooks_sample.gd`・`tests/editor_lua_author_reference.gd`（件数の更新だけ） | H4、**巻き戻しの部品 E1・E2 の取り込み後**（同じファイル） | implementer（一覧の定型は lightweight-worker でもよい） |
| H6 イベント側へつなぐ | `battle_event_handler` にイベント側の「戦闘中のイベント」をつなぐ | 未定 | イベント側のファイル（Codex の作業範囲） | **Codex のイベントエディター作業の後**・作者の許可 | 今回は仕様を書かない（入口の約束 §4 だけ決めておく） |

- 各 PR は reviewer の独立レビューの後、作者または指名された取り込み担当が取り込む。`battle_sim.gd` を触る段階（H1〜H4）は1つずつ順に行う。
- BATTLE-SUMMON-SKILLS の C++ の段階（SA）は HA と同じファイルなので HA の取り込み後。作者の Windows 確認を1回にまとめたいときは、HA と SA を1つの PR にしてもよい（§11-7）。
- H4 の次に `battle_sim.gd` を触るのは LUA-QUERY-FUNCTIONS の **Q4**（探す関数の戦闘側）、その後に BATTLE-SUMMON-SKILLS の S1〜。H5 の次に `lua_author_reference.gd` を触るのは Q6（3本の順番は LUA-QUERY-FUNCTIONS §11）。

## 9. 合格試験（headless。入力の試験は `root.push_input` で本物のマウス・キーを流す）

### HA（`native/core_tests/battle_hooks_native_test.cpp`。組み立ては `unit_growth_test.cpp` と同じ1行）
1. `notify_cast` の型だけ、攻撃・連射（始めの1回）・回復・補助・台本の予約で `EV_CAST` が1回ずつ出る。普通の兵では出ない。召喚の数の上限で止まったときは出ない。
2. `endure` の状態の人：倒れる攻撃で体力1で残り、`EV_ENDURE` が1つ、`EV_DEATH` は無い。状態が1重減り、0 で外れる。次の倒れる攻撃では倒れる。建物には効かない。`adjust_hp` で倒しても同じ。
3. `permanent` の状態は 3600 秒を過ぎても残り、`remove_effect` で外れる。チェックポイントの往復で残る。VERSION は 29 のまま。
4. 3つを使わない戦闘の照合値・既存の core_tests が変わらない。

### H1（`tests/check_battle_hooks.gd`）
1. 技の欄：`guard_lesson` の隊長が攻撃を受けるたびに合図の Lua が1回動き、`hook_unit()`・`hook_other()`・`hook_amount()`（その命中のダメージ）・`hook_detail()`・`hit_attacker()` が §2.3 の値。`exp_add` で経験値が増える。
2. `watch(u, "倒れた", "時戻し", {times = 1})`：u が倒れた刻みに1回だけ動く。`hook_other()` は最後に当てた人。`watch` の戻り値。日本語の名前と ID の両方で付けられる。`{["回数"] = 2}` も読む。
3. 「敵を倒した」は違う陣営だけ。「召喚した」は出た数と先頭。「レベルが上がった」は新しいレベル。Lua の `unit_damage` の命中も「攻撃を受けた・当てた」になる（巻き戻しの部品 D の後）。
4. 順番：同じ刻みの複数の合図が §3.1 の順に動く。65 回目以降は次の刻みに持ち越し、順番が変わらない。1025 件目の持ち越しは捨てて警告1回。合図の Lua の中の `unit_damage` で倒れた人の「倒れた」は次の刻み。
5. `times`・`seconds`（C++ の刻み）で外れる。同じ `(相手, 技, 名前)` は上書き。`unwatch`。257 件目は捨てて警告1回。無い名前・範囲外の値はエラー（戦闘は止まらず警告1回）。
6. 見張る人が倒れても動く。見張られる人が倒れたら `fallen` の後に外れる。勝敗が決まった刻みでは動かない。
7. 巻き戻し：保存の後に付けた `watch` が戻った後も残り、回数も戻らない。戻る直前の Lua の中の `watch` が戻った後に効く。持ち越しは捨てられる。
8. 途中保存：登録・回数・持ち越しがある戦闘は版 9 で、読み込むと同じ刻みに同じ順で動く。壊れた欄（範囲外・知らない合図・無い技・重なり）は拒否。合図の無い戦闘は今の版のまま。
9. `passive` の `valid()`：攻撃の欄・`on_hit_lua`・空の `hooks` が誤り。`passive` の人材の隊長は兵種の普通の攻撃で戦う。
10. 合図の無い戦闘は、C++ の呼び出しの回数・照合値が今と同じ（`check_strategy` の `9d4e0516a15f36f1`）。

### H2（`tests/check_battle_hooks_state.gd`・`tests/bench_battle_hooks.gd`）
1. `hp_below`（30）：31％→29％の刻みに1回。29％→20％では出ない。回復して 30％以上に戻り、また切ると出る。見張りを付けた時にもう切っていれば、その時は出ない。
2. `status_added`／`status_removed`：指定の状態だけ・省略でどれでも。重ね数の変化では出ない。倒れたときは外れたを出さない。
3. `area_enter`／`area_exit`：区域の端のマス（両端を含む）。倒れたときは出ない。無い区域名は警告1回で動かない。
4. `touch`：隙間がちょうど `distance` で出る。離れてまた近づくと再び出る。`to`・`origin`・`same_origin`・`side` の指定どおり。4096 組の打ち切りと警告1回。
5. 巻き戻し・途中保存の読み込みの直後に、もう満たしている様子の合図が誤って出ない。
6. 計測：ユニット 2000・様子の合図の登録 256 件で、1刻みの合図の処理時間を表示（合否ではなく PR に数字を書く。目安 1ms 未満。超えたら architect に相談）。

### H3（`tests/check_battle_hooks_cast.gd`）
1. 「技を使った」：人材の技・補助・回復で、技を始めた刻みに1回。`hook_detail()` が技 ID、`skill` の条件で絞れる。普通の兵では出ない。
2. 常に効く技の `statuses`：戦闘の始まりと遅れて着いた部隊にかかり、時間で切れない。「踏みとどまる」で体力1で残り、合図「踏みとどまった」が1回、その状態が1重減る。
3. 古い戦闘ライブラリでは警告1回で、ほかの合図は動く。

### H4（`tests/check_battle_event_entry.gd`、headless と、`tests/editor_battle_event_pause.gd`、描画あり）
1. `battle_event("真の姿")`：その刻みの最後に `battle_event_requested` が1回、`battle_event_waiting()` が要求を返す。`auto_finish_battle_events` が真ならすぐ終わり、次の刻みに「イベントが終わった」が要求した `hook_unit()` に1回。
2. 待っている間の `step()` は刻みを進めない（警告1回）。`finish_battle_event` の後に進む。勝敗が決まった刻みの要求は捨てられる。巻き戻しで要求は消えない。
3. 途中保存：待っている間に保存→読み込むと、同じ要求をもう一度知らせ、終えると続きから同じに進む。
4. 画面（`editor_battle_event_pause.gd`）：本物の戦闘画面で要求が出ると刻みが止まり、HUD に「イベント：真の姿」。その間に Space キーを `push_input` で押しても進まない。仮の受け手が終えると進み、警告が名前ごとに1回。`battle_event_handler` を差し込むと仮の受け手は動かず、差し込んだ側が終えるまで止まったまま。待っている間に F5 で保存できる。

### H5（`tests/editor_skill_hooks.gd`、描画あり・本物の入力。`tests/check_hooks_sample.gd`、headless）
1. 「技を追加 ▾」→「常に効く技を追加」を実クリック → 合図の行を「＋ 合図を足す」で足し、合図の一覧を下矢印キーと Enter で「攻撃を受けた」にする → Lua ボタンで本文を打つ → 保存 → 読み直しで `hooks` が残る。条件の欄が合図に合わせて出し分けられる。攻撃の技にも合図の行を足せる。
2. 状態の画面で「踏みとどまる」をクリックで入れると `endure: true` が保存される。
3. 見本：`b04_skill_sample` の見本2件（盾の心得・踏みとどまる真の姿）が `valid`、見本の作品の今の試験（`check_b04_skill_sample`・`editor_b04_skill_sample`）の編成と件数が変わらない。一覧の例の本文が組み立てられる（`editor_lua_author_reference.gd`）。

### 全段階の回帰
`check_battle_timers`・`check_battle_rewind`・`check_battle_rewind_lua`・`check_skill_hit_lua`・`check_extended_skill_hit_lua`・`check_target_select_lua`・`check_ally_buff_skill`・`check_growth_lua`・`check_summon_wave`・`check_battle_awakening_scene`・`check_battle_checkpoint`・`check_battle_objectives_2`・`check_b04_skill_sample`・`editor_skill_hit_lua`・`editor_lua_author_reference`・`check_strategy`（照合値 `9d4e0516a15f36f1` が変わらない）。結果は成功／失敗の数と失敗の抜粋だけを PR に書く。

## 10. 今回作らないもの
- イベント側（会話・選択肢）へつなぐこと（H6、Codex の作業の後）。
- 兵種（兵全員）に常に効く技を付けること（§12-3）。
- 状態の毒・地形の害を「攻撃を受けた」に含めること。「ダメージを受けた」という別の合図は後で足せる。
- 倒れた人を生き返らせること（踏みとどまるで代える。§12-4）。
- 合図の発動の見た目（粒子・文字）。
- 合図の Lua を技以外（ギミック・イベント）に書くこと。

## 11. おすすめで決めた点（作者は後で見直せる）
1. **合図を動かす Lua は「技の欄の合図の一覧」に置き、`watch` は名前で引く**（時限の印の `timer_lua` と同じ考え方）。関数そのものは途中保存に入れられないため、名前で持つ。
2. **だれが倒したか**は「同じ刻みで最後に当てた人」（経験値の撃破と同じ決まり）。
3. **攻撃を受けた・当てたは、技・攻撃の命中と Lua の `unit_damage` だけ**（毒・地形の害は入れない）。毎秒の小さな害で合図があふれないため。
4. **合図の Lua の中で起きた出来事の合図は次の刻み**。同じ刻みで「受けた → 返す → 受けた …」と止まらなくなるのを防ぐ。
5. **1刻み 64 回、持ち越し 1024 件**（時限の印の 64 件に合わせた）。
6. **`battle_event` は合図の Lua の中だけ**（要望どおり。ほかの場所へは後で広げられる）。
7. **C++ の追加は HA にまとめ、保存の形（VERSION 29）は変えない**。召喚の C++（SA）と1つの PR にまとめてもよい。
8. **見張る人が倒れても見張りは残る**（時限の印と同じ）。

## 12. 作者に相談したい点（おすすめ付き。おすすめ案で書いてある）
- 作者にまとめて聞く10点は LUA-QUERY-FUNCTIONS §16（ここの 2・3・4 を含む）。ここの 1・5〜8 はおすすめのまま進める。
1. **「合図」という名前が、既存の「結果の合図」と重なる**（ギミックの「結果の合図」、章の Lua の `battle_signal(id)`）。
   - 案1（おすすめ）：新しい方を「合図」、既存の方を画面と一覧では「結果の合図」と呼び分ける。コードは新しい方を `hook` にするので混ざらない。
   - 案2：新しい方を「きっかけ」など別の言葉にする。
2. **常に効く技の置き場所**：人材の戦闘の技は1つだけなので、攻撃の技と常に効く技を同時に持てない（BATTLE-SUMMON-SKILLS §15-2 の案1 `battle_passives` で解ける。相互参照）。
   - 案1（おすすめ）：今回は「どの技にも合図の欄を付けられる」＋「新しい種類 `passive`」。両方を持たせる人材の欄（常に効く技の一覧）は BATTLE-SUMMON-SKILLS の §「作者に相談したい点」の「ずっと残る技の保存の形」と一緒に決める。
   - 案2：今すぐ人材に「常に効く技の一覧」の欄を足す（保存の形にかかわるので、召喚側の相談と同時に決めたい）。
3. **兵種（兵全員）にも常に効く技を付けるか**（例：盾兵の全員が攻撃を受けると経験値）。
   - 案1（おすすめ）：今回は付けない（人材の隊長・召喚物・付与だけ）。兵は数千になりうるので、合図があふれて重くなる。H2 の計測を見てから別の段階で。
   - 案2：兵種の定義に `passives` の欄を足す。
4. **「倒れた → 本当の姿」の作り方**
   - 案1（おすすめ）：**「踏みとどまる」状態**（倒れる代わりに体力1で残る）を常に効く技でかけておき、合図「踏みとどまった」からイベント → 変身。倒れないので、勝ち条件（その人材を倒す）や部隊の隊長交代が先に起きない。
   - 案2：倒れた後に生き返らせる（`unit_revive`）。部隊の隊長交代・勝ち条件・召喚の数の後始末を全部戻す必要があり、C++ の変更が大きい。
5. **合図の Lua の中で起きた出来事の合図**：次の刻みに回す（おすすめ）／同じ刻みで続けて処理する（連鎖の上限が要る）。
6. **イベント側の作業を待つ間の代わり**
   - 案1（おすすめ）：入口だけ作り、つなぐのは Codex の作業の後（要望どおり）。
   - 案2：小さな段階を1つ足し、地図のギミックの開始条件の Lua に `battle_event_requested("名前")` を足す。既存の「会話で戦闘を止めるギミック＋変身」で、今すぐ例の流れを試せる（`gimmick_trigger.gd`・`gimmick_runner.gd` を触る。イベントエディターのファイルは触らない）。
7. **勝敗が決まった刻みの `battle_event`**：捨てる（おすすめ。戦闘の後の会話は章のイベントで作れる）／戦闘の結果の後に流す。
8. **Lua の書き方**：`{回数 = 1}` は Lua 5.4 の決まりで書けない。英字のキー `{times = 1, seconds = 30}` を正式にし、日本語は `{["回数"] = 1}` の形でも読む（おすすめ）／英字だけにする。合図の名前は `"倒れた"` のように日本語の文字で書ける。

## 13. H2 の実装で決めた細かい点（#1578）
- 様子の合図の「前の刻み」の記録は見張られている人だけ取り、途中保存に入れない。戦闘の始め・巻き戻しの後・読み込みの後に今の状態から取り直す。`watch` を付けた人は、付けた時点で記録の無い欄だけ埋める（付けた刻みの変化は出ず、次の刻みから比べる）。合図の係を通らない刻みが挟まったら古い記録は捨てる。
- `watch` の条件の欄は4つ目の表に英字で書く（`percent`・`status`・`area`・`distance`・`to`・`origin`・`same_origin`・`side`）。合図ごとに使える欄だけ。登録の `params` は整えた形（`BattleHooks.normalize_params`）で、途中保存は版9のまま。技の欄で `on` の無い行は条件を持てない。
- 「体力が○％を切った」の日本語名は表のとおり `体力が○％を切った`（ID の `hp_below` も可）。体力の％は「体力×100÷最大」で出す。
- 「触れた」の隙間は 体の半径どうしを引いた値（0 未満は 0）。`distance` との比べは 1e-5 の余裕を見る。4096組の数え方は、指定に合った生きている相手との比べ1回につき1組。打ち切られた登録はその刻みは記録せず、次の刻みは取り直し（何も出ない）。
- 計測（`tests/bench_battle_hooks.gd`、ユニット2000・見張り256件）：1刻みの合図の処理の平均は約 3 ms（目安 1 ms を超える。ほとんどが「触れた」の 4096 組の比べ）。
- 4096組は1刻みに全体で共有し、見張られる人の番号の小さい順に使う。「触れた」の見張りがとても多いと、番号の大きい人の「触れた」が出ない刻みが続くことがある（独立レビューで確認。普通の作品は見張り数件なので問題にならない。困ったら近い人から探す形に直す）。
- 計測の判断（独立レビュー）：最悪でも約 4 ms で頭打ち（1刻み約 33 ms の1割弱）なので、今は上限を下げない。H5 のエディターで見張りの目安件数を示す。
- H2 では `scripts/skill_hit_lua.gd` も変えた（Lua の `watch` の条件の欄を読むため。条件の無い `watch` は H1 と同じ6つ組のまま）。

## 14. H4 の実装で決めた細かい点（#1603）
- 合図「イベントが終わった」（`event_done`）の条件の欄は `event`（1〜64バイト、省略＝どのイベントでも）。技の欄の行でも `watch` の4つ目の表でも書ける（`BattleHooks.normalize_params`）。振り分けは終わった時に合図を出す側（`_hooks_enqueue`）で行う。
- `finish_battle_event(seq)` は、列のどの要求でも番号で終えられる（先頭でなくてもよい）。終えた要求は「イベントが終わった」を持ち越しの列（`hook_queue`）の後ろに入れるので、次の刻みに動き、途中保存にも入る。
- 待っている間の `step()` は、`auto_finish_battle_events` が真なら知らせていない要求を知らせて終えてから進む（途中保存を自動の戦闘に読み込んだとき用）。偽なら進めずに戻り、1戦闘1回警告。
- `battle_event_reannounce()`：待っている要求を全部もう一度知らせる。画面側（`main.gd`）が新しい戦闘につなぐとき（`_setup_battle_view`）に呼ぶ。`restore_checkpoint` は `auto_finish_battle_events` が偽のときだけ、読んだ要求をその場で知らせる。
- `battle_event` は合図の Lua 以外・1回の実行で2回目・名前が1〜64バイトでないときは Lua のエラー（要求は作らず、戦闘は止まらない。警告）。
- 途中保存は版9のまま。`battle_events`・`battle_event_seq` は待っている要求があるときだけ入れ、2つそろっていないか版9未満なら拒否。要求の検査は `BattleHooks.events_valid`（件数16以下・番号の範囲・`seq` は昇順で `battle_event_seq` 未満・名前1〜64バイト・`skill` は今の型 ID）。
- `main.gd`：`battle_event_handler` には要求の辞書 1 つが渡る。外の受け手は終えたら `sim.finish_battle_event(seq)` を呼ぶ。ギミックの会話が出ている間は渡さない（会話が先）。仮の受け手の警告の記録は `_battle_event_warn_log`。
- 試験：`check_battle_event_entry`（headless）・`editor_battle_event_pause`（描画あり）。`editor_lua_author_reference` の「31件」の2項目は H4 より前から失敗している（取り込み前の HEAD でも同じ失敗。件数の食い違いで、H5 の「件数の更新」で直す）。
