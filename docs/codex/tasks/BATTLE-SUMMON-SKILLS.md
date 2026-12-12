# BATTLE-SUMMON-SKILLS：召喚の設定・人材の写し・狙われない状態・変身・技の付与

- 元の要望：作者 2026-12-12（図は作者の共有フォルダ `ui/summon-plan.png`）。Issue は作成時に記入し、#228・#639 に記録する。
- 作者の要望（変えない）：
  1. 召喚の設定を**技ごとに選べる**ようにする（①呼ぶもの ②部隊 ③動ける範囲 ④消えるとき ⑤強さ ⑥出る場所 ⑦数 ⑧陣営 ⑨限度数）。**作者決定 2026-12-12：①〜⑨を全部作り、★を初期値にする**。⑧は味方・敵・中立（中立は C++ の team 2）、⑨は A（技の欄 `limits`）＋B（Lua の `summon_count`）＋C（状態・Lua の `summon_limit_add` で足し引き）を全部作る（§1.3・§1.4）。今の C++ の `SummonWave`（兵種・1回の数 ≤12・同時 ≤24・溜め）と互換を保ち、今の `alive_cap` は ⑨ A の1行として読み替えて動きを変えない。
  2. **人材も呼べる**：人材 ID で名指し（**1つでも配列でも**。配列なら並べた全員を呼ぶ）。「ゲーム中の人材からランダム」などの**選び方は召喚に作り込まず**、探す関数（`find_persons`・`pick_random` など、[LUA-QUERY-FUNCTIONS.md](LUA-QUERY-FUNCTIONS.md)）で選んだ配列を渡す（作者決定 2026-12-12）。レベル・能力はそのゲーム中のその人材と同じ。呼ばれた人材は戦闘だけの「写し」で、戦闘後は消え、本人（戦略側）は変わらない。写しは「元の人材 ID」を持ち、合図・`select_units` で「同じ人物」を探せる。召喚でしか出ない兵種は今の兵種データで足りる（召喚専用の区分は作らない）。
  3. 例（作品名は本体に入れない）：並行世界から同一人物を呼ぶ敵。写しに「元の人材と一定距離に近づいたら、写しは即死し、元には大ダメージ」の技を付けて呼ぶ。
  4. 「狙われない」は**状態**として作る：常に効く技にも、発動で30秒にも、Lua の `status_apply` からも付けられる。
  5. **変身**：人材を保ったまま兵種・見た目・技を替える（本当の姿になる）。
  6. **技の付与・コピー・削除（奪う）**：例 相手の技を奪って味方に渡す。効き目は「戦闘中だけ（戦闘が終わると元に戻る）」と「ずっと残る（人材のデータが変わる）」の2種類。変身も同じ2種類。
  7. Lua：`summon_unit{...}`・`summon_person{...}`（どちらも ID 1つでも配列でも受け取る）・`skill_grant`／`skill_remove`／`skill_copy`（範囲 `"battle"`｜`"permanent"`）・`transform` など。
  8. 「ランダムに選ぶ」などの選び方は召喚に作り込まず、探す関数と配列の小関数（`pick_random` など）で組む（**作者決定 2026-12-12**「いきなり仕様にせず自由度を高く」）。召喚の技のデータも Lua も、受け取るのは「ID 1つか配列（配列なら全部）」だけ。
- 起点：`prototypes-02-09`。段階ごとに 1 Issue・1 PR（§11）。設計時の HEAD は `3c0398da`。ファイルのパスは `prototypes/09_strategy/` から見た形（`native/core/…`・`scripts/…`）。**合図（[BATTLE-HOOKS.md](BATTLE-HOOKS.md)）と、探す関数の戦闘側（[LUA-QUERY-FUNCTIONS.md](LUA-QUERY-FUNCTIONS.md) の Q4）の後に行う**（同じ `battle_sim.gd`・`skill_hit_lua.gd` を変えるため。「触れた」の合図・常に効く技 `passive`・常にかかる状態は合図の側、戦闘へ渡す人材の写し `_person_snapshot`・`find_persons`・配列の小関数は Q4 で作る）。3本の段階の順番は LUA-QUERY-FUNCTIONS §11、原作の関数との対応は同 §10。
- **触らないファイル（全段階）**：`scripts/strategy/scenario_event_editor.gd`・`scenario_event.gd`・`scenario_event_view.gd`・`cutscene_editor.gd`・`strategy_map_editor.gd`、`scripts/event_runner.gd`、`SConstruct`、既存の合格試験の期待値（§12 で明記した件数の更新を除く）。
- §15 の相談点は作者の返事待ち。おすすめ案で書いてある。**S6（ずっと残る変更と、⑨の `forever` の保存）は返事が来るまで始めない**。ほかの段階は返事で変わる値だけ直せば済むようにしてある。

## 用語（初心者向け）
- **召喚物**：技で戦場に呼んだユニット。C++ では `summon_source`（呼び手の番号）を持つ。経験値は呼び手の本人へ回る（今と同じ）。
- **写し**：人材を呼んだときに出る、その人材と同じ強さ・技のユニット。戦闘の中だけにいて、戦略側の本人とは別。
- **元の人材（origin）**：写しの元になった人材の ID。本人の隊長は自分の ID。「同じ人物」＝元の人材が同じユニット。
- **使い手**：召喚・付与などを行った人（その Lua の `hit_attacker()`、技なら技の持ち主）。
- **付与・コピー・削除**：技をユニットに足す・ほかのユニットの技を写して足す・外す。「奪う」は「コピーしてから相手から削除」。
- **範囲 battle／permanent**：battle＝戦闘中だけ（戦闘が終われば元どおり）。permanent＝ずっと残る（戦闘の後、戦略側の人材のデータが変わる）。
- **型**：C++ が持つ「兵種＋技」の能力の組。戦闘の始めにまとめて登録している。**後から型を足す**＝戦闘の途中で、必要になった組だけ登録すること（§8）。
- **区切り**：巻き戻しで、その時より前へは戻らないようにする印（BATTLE-REWIND §3.4）。召喚でユニットが増えた刻み・覚醒の刻みは今も区切りになる。

## 0. 今の作り（2026-12-12 調査、HEAD 3c0398da）
- 召喚の技 `kind: "summon_wave"`：`unit`（兵種 ID）・`count`（1〜12）・`alive_cap`（`count`〜24）・`windup`（0.01〜10 秒）・`reach`・`summon_particles`（`combat_skill.gd` :120・:332）。C++ は `SummonWave {unit_type, count, alive_cap, windup}`（`battle_core.h` :307）。
  - 発動は C++ の攻撃の順番の中（`start_attack` :1116 の召喚の分岐 :1160、生きている召喚物（使い手ごとの `summon_alive`）が `alive_cap` 以上なら出さない）。その前に発動条件の門（`SkillCastGate::permits`、:1275 ほか）を通る。溜めの後、刻みの最後に `resolve_summon_waves`（:2761）が出す。出る場所は使い手のまわり1〜3マスの輪を行・列の順に見て、通れない・重なる場所を避ける（`summon_positions` :2725）。いつも**新しい部隊**（使い手と同じ陣営）で、先頭が隊長。
  - 召喚物は召喚できない（`u.summon_source < 0` のときだけ発動）。**使い手が倒れても召喚物は残る**。強さは兵種の素の値（レベルの加算なし）。
  - 召喚物の部隊は普通の部隊と同じく自動で戦う。プレイヤー側なら、人材プレイ（`_player_person`）でなければ今もクリックで指示できる（`main.gd` :746 `_player_owns_squad`）。
  - 経験値は `battle_growth.gd` の `owner_of` で呼び手の本人へ（`summon_sources`）。
- 変身：C++ `transform_unit(unit, type)`（`battle_core.cpp` :199）は番号と部隊を保って型だけ替える。生きていない・建物・**召喚物**・同じ型は拒否。GDScript は `awaken_person`（`battle_sim.gd` :1576）で、ギミックの会話トラック（`awakening_person/unit/skill/persistent`）から使う。姿の型は**戦闘の始めに登録**（`_register_awakenings` :1426）。覚醒は区切りになる（`rewind_cut("覚醒")`）。`persistent` の覚醒は戦果 `awakenings` で戦略へ渡り、**隊長が生き残ったときだけ** `core.gd` `_apply_lasting_awakening`（:2586）が人材の `leader`・`battle_skill` を書き換える。
- 人材のデータ（戦略の保存 `vahren-strategy-save` 版1、`core.gd` `to_dict` :1341）：戦闘の技は `battle_skill`（**1つだけ**）。内政用の `skills`（配列）は別物。章の Lua の `person_forms`（昇格）でも `leader`・`battle_skill` を変えられる。
- 型は**すべて `native.begin` の前に登録**している（`_setup_rest` :660〜）。C++ の `add_unit_type` は後からでも足せる作りだが、GDScript の型ごとの表（`types`・`type_ids`・`motion_rigs`・Lua のマスク）と途中保存の復元は、始めに登録した型だけを前提にしている。
- 陣営（team）は 0 青・1 赤・2 どちらでもない（地図に置いた物で持ち主の無いもの。`structures.gd` :74、建物でない部隊も `add_squad` で team 2 になりうる）。CPU が命令を出すかは陣営ごとの `auto_team[3] = {true, true, false}`（`battle_core.h` :675。チェックポイントに保存 `battle_checkpoint.cpp` :215。GDScript の `auto_teams` は 0・1 だけ）。**team 2 を true にすると、地図に置いた team 2 の部隊まで動き出す**ので使わない（§1.3）。
  - team 2 の今の扱い：`deploy_reserve`（`battle_core.cpp` :260、検査 :262）と `withdraw_squad`（:3220、検査 :3223）は team 0・1 だけ受け付ける。勝敗 `check_end`（:3507、数えるのは :3510 の `team < 2`）は team 2 を数えない。範囲の技 `splash_hits`（:2278）は陣営の番号が違えば当たる。対象選び `select_targets` の `SIDE_ALLY`・`SIDE_ENEMY`（:2567・:2569）も番号の違いで敵味方を決める。CPU の狙い（:841）は番号が違う部隊を敵として選ぶ。Lua の `unit_side` は番号をそのまま返す（`battle_sim.gd` :2774）。ギミックの `unit_count(team)` は 0・1 だけ（`gimmick_trigger.gd` :9）。経験値（`battle_growth.gd` :142）は当てた人と受けた人の陣営の番号が違えば、呼び手の本人へ入る。
- 遅れて着く部隊 `deploy_reserve`、部隊を人について行かせる `order_follow(person, target)`（近くで待つ距離 1.8 マスで固定）がある。
- 戦略の戦闘の部隊は `strategy_battle.gd` :55〜 で人材から作る（`SquadAuthoring.apply_person`）。戦闘側は戦略の人材一覧を持っていない（出撃した人材の部隊だけ）。→ LUA-QUERY-FUNCTIONS の **Q4** で全人材の軽い写し `stage._person_snapshot` を渡すようにする。S3 はそれに写しを作るための欄を足して使う。

## 1. 召喚の設定（技の欄 `summon`）

### 1.1 選べるもの（★＝初期値。作者決定 2026-12-12「★の初期値で作る」）
| 決めること | 選べるもの | データ | 作り |
|---|---|---|---|
| ① 呼ぶもの | 兵種 ID を1つ ★（今の `unit`）／兵種 ID の配列（**並べた全部**を、並べた順にそれぞれ `count` 体）／人材 ID を1つか配列（§2） | `unit`: 兵種 ID か、その配列（1〜8 件）。`persons`: 人材 ID か、その配列（1〜8 件） | GDScript。**選び方（ランダム・順番に回す）の欄は作らない**。ランダムに選ぶ技は Lua の `pick_random` で書く（§1.1 の下） |
| ② 部隊 | 別の部隊で勝手に戦う ★（今の作り）／使い手の部隊に入る／別の部隊でプレイヤーが指示 | `squad`: `"new"`★／`"join"`／`"new_player"` | `join` は C++（§7）。`new_player` は `main.gd` |
| ③ 動ける範囲 | 自由 ★／使い手か指定のユニットの周り○マス | `follow`: 無し★／`{"to": "caster"｜"person", "person": 人材ID, "radius": 1〜12}` | C++（§7 のつなぎ） |
| ④ 消えるとき | 使い手が倒れたら消える ★（消えない も可）＋○秒で消える（0＝消えない★） | `vanish_with_caster`: true★、`seconds`: 0★〜3600 | GDScript＋C++ の「消す」（§7） |
| ⑤ 強さ | 使い手のレベルの○％ ★（初期 20％）／兵種の決まったレベル | `level`: `{"percent": 20}`★（1〜1000）／`{"fixed": 1〜99}` | GDScript（`set_unit_growth`） |
| ⑥ 出る場所 | 使い手のそば ★／狙った地点／指定のユニットのそば | `place`: `"caster"`★／`"target"`／`"person"`（`place_person`: 人材ID） | C++ の出る場所の計算を中心だけ替えて使う |
| ⑦ 数 | 1回に出る数・同時に居られる数（今あるもの） | 今の `count`・`alive_cap` | 今のまま |
| ⑧ 陣営（**作者決定 2026-12-12**） | 使い手の味方 ★（今の作り）／使い手の敵／中立（どちらも攻撃し、どちらからも攻撃される） | `side`: `"ally"`★／`"enemy"`／`"neutral"`（Lua の `summon_unit`・`summon_person` も同じ） | 中立は C++ の今ある3つ目の陣営 team 2 を使う。決まりは §1.3 |
| ⑨ 限度数（**作者決定 2026-12-12「A＋B＋C を全部作る」**、図 summon-limits.png。原作の形を固定にせず部品の組み合わせ） | A：技の欄 `limits` に決まりを並べ、全部満たすときだけ召喚できる。B：発動条件の Lua などで `summon_count{...}` を読んで決める。C：状態・常に効く技（その `statuses`）・Lua の `summon_limit_add` で A の上限を足し引き | `limits`（§1.4）、状態の欄 `summon_limit`（§1.4） | 今の `alive_cap` は A の `{"what": "alive", "by": "skill", "max": alive_cap}` として読み替え、今の技の動きは変えない（§1.4）。`forever` は S6 で保存の形を決める |

```json
"spirit_call": {"name": "霊を呼ぶ", "kind": "summon_wave", "unit": "spirit", "count": 2, "alive_cap": 4,
  "reach": 6, "windup": 0.5,
  "summon": {"squad": "new", "vanish_with_caster": true, "seconds": 0,
             "level": {"percent": 20}, "place": "caster", "side": "ally",
             "limits": [{"what": "uses", "by": "caster", "span": "battle", "max": 3}]}}
```
- **互換の決まり**：`summon` の欄が**無い**召喚の技は、今と1文字も変わらない動き（C++ の今の道、消えない、兵種の素の強さ、使い手の味方、限度は `alive_cap` だけ）。保存済みの技はそのまま同じに動く。スキルエディターで**新しく作る**召喚の技には ★ の値で `summon` の欄を書く（§10）。
- `summon` の欄がある技は「GDScript が出す道」（§1.2）を通る。欄の検査（`CombatSkill.valid()`）：上の表の値と範囲、`unit` は兵種 ID か 1〜8 件の配列、`place_person` は `place: "person"` のときだけ、`follow.person` は `to: "person"` のときだけ、`squad: "join"`・`"new_player"` は `side: "ally"` のときだけ、`limits` は §1.4 の範囲。知らないキー（以前の案の `pick`・`units` を含む）は誤り。`unit` が配列のとき、C++ の型の兵種の番号には先頭を入れる（発動に要るだけで、出す物は GDScript が決める）。
- **ランダムに選んで呼ぶ技**は召喚の欄に作り込まず、Lua で書く（作者決定 2026-12-12）。例：補助・攻撃の技の命中時の Lua、または合図の Lua で `summon_unit{unit = pick_random({"wolf", "bat", "spirit"}, 1)}`。ゲーム中の人材から条件で選ぶのも同じ（`find_persons`＋`pick_random`、§2.1・§6）。
- `grant`（任意）：呼んだユニットに付ける技 ID の配列（最大 4、範囲 battle。§5）。
- `persons`（任意）：人材を呼ぶ（§2）。`unit` の代わりに使える。

### 1.2 GDScript が出す道（`summon` の欄がある技）
1. 発動と溜めは**今と同じ C++ の順番**（`start_attack` → 溜め → 刻みの最後）。ただし型に「後で出す」の印（`SummonWave::deferred`）があり、溜めが終わった刻みに C++ は出さずに出来事 `EV_SUMMON_DUE`（a＝使い手、`cast_profile`＝技の型）を出す（§7）。
2. その刻みの GDScript（時限の印の後・経験値のレベル上げの前。合図の処理より前なので「召喚した」はその刻みに出る）が、出来事の順に1件ずつ出す：①の兵種（配列なら並べた順）→ ⑥で中心を決める → ⑧の陣営 → `native.summon_units`（§7）→ ⑤の強さ → ②・③・④・⑧の設定を係（新規 `scripts/battle_summons.gd`）に記録 → `grant` の技を付ける → ⑨の数え（§1.4）を進める。
3. 出す数＝①の合計（`count` × 並べた件数）を、⑨ A の各行の残り（`spawned`・`alive` の行）で切った数。`uses` の行が使い切りなら 0。0 なら何もしない（今と同じ）。配列のときは並べた順に、切られた所で止める。
4. 出たユニットは次の刻みから動く（今と同じ）。合図「召喚した」も今の道と同じに出る。
- ① に乱数は使わない（並べた全部を出す）。
- ⑤ 使い手のレベル：成長がある戦闘は `growth.level_of(使い手)`、無い戦闘は部隊の `leader_level`（無ければ 1）。`max(1, floor(レベル × percent / 100))`。`fixed` はその値。兵種の上限（`Growth.level_cap`）で止める。召喚物は経験値を持たない（今と同じ）。
- ⑥ `target`：使い手のその時の狙い（`get_targets`）の位置。狙いが無ければ使い手のそば。`person`：その人材の生きている隊長（本人を先に、居なければ写し）の位置。居なければ使い手のそば。
- ④ 使い手が倒れた・撤退した刻み、または `seconds` が過ぎた刻み（C++ の刻みで数える）に、係が `native.dismiss_unit`（§7）で消す。消すときは倒れた扱いにしない（撃破の経験値・合図「倒れた」は出ない）。
- ② `new_player`：人材プレイでも、使い手を操る人がその部隊をクリックで指示できる（`main.gd` の `_player_owns_squad` に「呼び手をたどると自分の人材」の条件を足す）。`new`（★）は今と同じ（人材プレイでなければ今も指示できる。§15-6）。
- ③ `follow`：部隊を指定のユニットにつなぐ（`native.set_squad_leash`、§7）。つないだ先が倒れたら自由になる。

### 1.3 ⑧ 陣営の決まり（作者決定 2026-12-12：味方・敵・中立。中立は team 2）
| | `ally`★ | `enemy` | `neutral` |
|---|---|---|---|
| C++ の team | 使い手と同じ | `1 − 使い手の team`（使い手が team 2 なら召喚しない・false） | 2 |
| 誰が動かす | 今と同じ（陣営の `auto_team` に従う。プレイヤー側なら指示できる。②） | **CPU がいつも動かす**（部隊ごとの印 `cpu_always`、§7）。プレイヤーは指示できない | **CPU がいつも動かす**（同じ印）。プレイヤーは指示できない |
| 勝敗（`check_end`） | 使い手の陣営に数える（今と同じ） | 相手の陣営に数える（相手の最後の1体になりうる） | **数えない**（team 2 は `team < 2` の外） |
| 範囲の技（`splash_hits`） | 今と同じ | 相手の陣営として | **両方の陣営の範囲の技を受け、両方に当てる**（番号が違えば当たる）。team 2 どうし（地図の team 2 の物を含む）は味方の扱い（`friendly_fire` に従う） |
| 対象選び（`select_units`・技の `target`） | 今と同じ | 相手の陣営として | 中立から見て青・赤はどちらも `enemy`、青・赤から見て中立は `enemy`。中立どうしと team 2 の物は `ally` |
| Lua の `unit_side` | 使い手の番号 | 相手の番号 | **2**（作者向けの一覧に「2＝中立」と書く） |
| ギミックの `unit_count(team)`・`units_in_area(team)` | 数える | 数える | **数えない**（0・1 だけのまま。中立を数える欄は今回作らない） |
| 合図「敵を倒した」（BATTLE-HOOKS §1） | 今と同じ | 番号が違う相手を倒せば出る | **出る**（中立が青・赤を倒しても、青・赤が中立を倒しても。番号が違えば「敵」） |
| 経験値（`battle_growth.gd`） | 今と同じ（呼び手の本人へ） | 呼び手の本人へ。ただし**呼び手と同じ陣営の相手**に当てた・倒した分は入れない | 同左（呼び手の本人へ。呼び手と同じ陣営の相手の分は入れない） |
| 戦果・戦略 | 召喚物は戦果に入らない（今と同じ） | 同左 | 同左 |
- 経験値の決まりは `battle_growth.gd` の「陣営の番号が違えば」を「**呼び手（`owner_of`）と受けた人の陣営の番号が違えば**」に替える。`side` を使わない戦闘では呼び手と召喚物の陣営が同じなので、今と同じ結果（S2 の試験で照合値を確かめる）。
- `side: "enemy"`・`"neutral"` の召喚物は、`squad: "join"`・`"new_player"` を使えない（検査で誤り）。`follow` は使える（使い手のそばを離れない敵・中立）。
- `main.gd` の `_player_owns_squad`（:746）は、`cpu_always` の部隊なら偽を返す（プレイヤーの陣営に出た「使い手の敵」の部隊をクリックで指示できないように）。
- 中立・敵の部隊は撤退（`withdraw_squad`）できない（中立は今の C++ の決まり :3223 のまま）。消すのは ④ の `dismiss_unit`。
- 表示：中立は今の team 2 の物と同じ色で描く（`battle_view.gd` が team 2 を描けることを S2 の試験で確かめる。描けなければ S2 で直す）。
- **`auto_team[2]` は変えない**（true にすると地図の team 2 の部隊も動き出し、チェックポイントにも保存されるため）。代わりに部隊ごとの印 `cpu_always`（§7）を使う。

### 1.4 ⑨ 限度数（作者決定 2026-12-12：A＋B＋C）
**A：技の欄 `limits`**（`summon` の中、最大 8 行。全部の行を満たすときだけ召喚できる。行が無ければ無制限＝`alive_cap` の行だけ）
```json
"limits": [
  {"what": "uses",    "by": "caster", "span": "battle",  "max": 3},
  {"what": "alive",   "by": "side",                       "max": {"stat": "level", "percent": 10, "add": 1}},
  {"what": "spawned", "by": "skill",  "span": "forever",  "max": 20}
]
```
| 欄 | 値 | 意味 |
|---|---|---|
| `what` | `"uses"`／`"spawned"`／`"alive"` | 何を数える：使った回数（1体以上出た召喚を1回）／出た体数の合計／今生きている召喚物の数（倒れた・消えたものは数えない） |
| `by` | `"skill"`／`"caster"`／`"squad"`／`"side"`／`"field"` | 誰ごと（入れ子）：この使い手がこの技で呼んだ分／この使い手が呼んだ全部（どの技・Lua でも）／使い手の部隊の全員が呼んだ全部／**使い手の陣営**の全員が呼んだ全部（召喚物の陣営ではなく呼び手の陣営で数える。呼び手の陣営は `summon_source` を辿った本人の陣営から引く）／戦場の全員が呼んだ全部 |
| `span` | `"battle"`（既定）／`"forever"` | いつまで：この戦闘の中だけ／戦略をまたいで数え続ける（**S6 で保存の形を決めてから受け付ける**。S2〜S5 の検査では誤り「ずっと数える限度数は S6 の後で使えます」）。`alive` と `forever` の組は誤り |
| `max` | 0〜9999 の整数、または `{"stat": 能力, "percent": 1〜1000, "add": -99〜99}` | 上限。能力は `"level"`（⑤と同じ使い手のレベル）か `Growth.STATS`（`hp`・`atk`・`def`・`speed`）の使い手の今の値。`max(0, floor(値 × percent / 100) + add)` |
- 調べる時：(1) **発動の前**に、発動条件の門（`SkillCastGate`）で全部の行を見て、どれかが満たされなければ発動しない（溜め・待ち時間・合図「技を使った」は起きない。今の `alive_cap` と同じ）。(2) **出す時**（§1.2 の 3）にもう一度見て、`spawned`・`alive` の行の残りで数を切る（溜めの間にほかの人が呼んだ分。`squad`・`side`・`field` の行で起きる）。
- `limits` を持つ技の型は、発動条件の印（今の `_cast_lua_mask`）を立て、`_evaluate_skill_cast_lua` が「A の行 → 作者の発動条件の Lua（あれば）」の順に見る（Lua が無ければ A だけで決める）。C++ は使い手の番号を門へ渡す（§7）。
- **今の `alive_cap` の読み替え**：`summon` の欄が**無い**技は C++ の今の数え（使い手ごとの `summon_alive` と `alive_cap`）のまま変えない。人材の攻撃の技は1つだけなので、今の作品では「使い手ごと」と「使い手×技（`by: "skill"`）」は同じ結果になる。`summon` の欄が**ある**技は、`alive_cap` を A の先頭の行 `{"what": "alive", "by": "skill", "max": alive_cap}` として GDScript が調べ、C++ の型の `alive_cap` には上限 24（`SUMMON_ALIVE_MAX`）を入れる（使い手ごとの同時 24 の決まりは C++ に残す）。エディターとエラーの文では、どちらも「同時に居られる数（この技）」と見せる。
- Lua の `summon_unit`・`summon_person`（§6）は A の行を**見ない**（使う側が B で決める）。ただし数えには入る（その Lua を動かしている技の分として）。

**B：Lua で数を読む `summon_count{...}`**（読むだけ。整数を返す）
```lua
-- 発動条件の Lua：この戦闘で、陣営の召喚物が5体未満のときだけ
return summon_count{what = "alive", by = "side"} < 5
```
- 欄：`what`（必須）・`by`（必須）・`span`（既定 `"battle"`。`forever` は S6 の後）・`unit`（誰から見るか。既定は使い手＝発動条件なら技を使う人、ほかは `hit_attacker()`）・`skill`（`by: "skill"` のときの技 ID。既定は今の技）。
- 呼べる場所：発動条件（`skill_cast_lua.gd`。S2 で読む関数をこの1つだけ足す）・命・補・印・合。

**C：上限の足し引き**（足した値は A の `max` に足し、0 未満は 0）
- 状態の欄 `summon_limit`（`effect_defs`、最大 4 件）：`[{"add": -99〜99, "what": 省略＝どれでも, "skill": 技 ID 省略＝どれでも}]`。その状態がかかっている**使い手**の行に、`add × 重ね数` を足す。常に効く技は `statuses`（BATTLE-HOOKS §2.1）でこの状態をかければ常に効く。補助の技の状態なら時間で切れる。
- Lua：`summon_limit_add(u, n, {what = ..., skill = ...})`（要求。Lua が正常に終わった後に適用。戦闘の終わりまで残る。`n` は -99〜99、合計は -999〜999 で止める）。呼べる場所：命・補・印・合。戻る直前の Lua では消える要求として捨てる。巻き戻しでは**戻らない**（時限の印と同じ。召喚そのものが区切りなので数えも戻らない）。
- 1人の足し引きは「状態の分（今かかっているもの）＋ Lua の分」。

**数えの持ち方**：係（`battle_summons.gd`）が `uses`・`spawned` を「`by` の鍵（使い手の番号＋技 ID／使い手の番号／部隊の番号／陣営／戦場）」ごとに持つ。`alive` は今の召喚物の表から数える（持たない）。`forever` は S6（§9.1）。

## 2. 人材を呼ぶ（写し）

### 2.1 データ
```json
"other_self": {"name": "写し身の召喚", "kind": "summon_wave", "count": 1, "alive_cap": 1, "reach": 6, "windup": 1.0,
  "summon": {"persons": ["hero_a"], "squad": "new", "vanish_with_caster": true, "seconds": 0,
             "place": "person", "place_person": "hero_a", "side": "ally", "grant": ["paradox_touch"]}}
```
- `persons`：人材 ID か、その配列（1〜8 件、名指し）。**並べた全員を1人ずつ、並べた順に**出す（重なりは重なった数だけ）。`count` は書かない（書くなら並べた人数と同じ。違えば誤り）。C++ の型の `count` には並べた人数を入れる。ランダムに1人など選び方は下の Lua で書く。
- **ゲーム中の人材から条件で選ぶ技**は、データの欄を作らず Lua で書く（どの Lua の呼び所でも動く。§6）：
  ```lua
  -- 援軍の幻：使い手の勢力の、この戦闘に出ていない人材から1人を60秒だけ呼ぶ
  local me = unit_person(hit_attacker())
  local ids = find_persons{faction = person_get(me, "faction"), in_battle = false}
  summon_person{person = pick_random(except(ids, {me}), 1), place = "caster", seconds = 60}
  ```
- `persons` があるとき、`unit`・`level` は書かない（誤り）。強さは人材のもの。
- `summon_wave` の C++ の発動には兵種の番号が要るので、人材を呼ぶ技の型には GDScript が使い手自身の型の番号を入れる（出す物は GDScript が決めるため使われない）。

### 2.2 写し元の一覧（戦闘の始めに受け取る）
- 一覧そのものは LUA-QUERY-FUNCTIONS の **Q4** で作る `stage._person_snapshot`（全人材の軽い写し、`person_order` の順。`find_persons`・`person_get` もこれを読む）。
- S3 では、写しを作るのに要る欄を `PersonQuery.snapshot`（`scripts/person_query.gd`）に足す：`"growth", "growth_pct", "growth_max", "equipment", "leader_motion"`（S6 で `battle_passives` も）。この戦闘に人材を呼ぶ技・`summon_person` を書いた Lua が1つも無ければ、足す欄は省く（重さを増やさない。判定は技の種類と Lua の本文に `summon_person` があるか）。
- 写しの無い戦闘（ステージ制など）：Q4 の決まりどおり出撃枠の人材だけ。名指しの人材が一覧に無いと、警告1回でその人は出ない。
- 戦闘に本人が出ていれば、**その時点の戦闘中の値**（レベル上げの分を含む）を使う。出ていなければ一覧の値。

### 2.3 写しの決まり
- 1人の写し＝**隊長1人だけの部隊**（兵は連れてこない。§15-5）。`squad: "join"` なら使い手の部隊に入る。
- 型：人材の `leader`（兵種）＋`battle_skill`＋本人の補正（`battle_bonuses`・装備）で、`SquadAuthoring.apply_person` と同じ作り方。**後から型を足す**（§8）。
- 陣営は ⑧ の `side`（★使い手と同じ。`enemy`・`neutral` も §1.3 の決まりで呼べる。例：使い手の敵として本人の写しを呼ぶ）。C++ では召喚物（`summon_source`＝使い手）。経験値は使い手の本人へ（今の召喚物と同じ。§1.3 の決まり）。
- C++ の `Unit.person` は **-1**（勝ち条件の「この人材を倒す」・`battle_person_state`・戦果は本人だけを見る）。代わりに `Unit.origin`＝元の人材の番号を付ける（§7）。
- 戦闘の後は残らない。戦果・戦略側の人材は変わらない。写しへの `permanent` の付与・変身は受け付けない（false）。
- 同じ人材の写しは、同時に何人いてもよい（`alive_cap` と ⑨ の行まで）。

### 2.4 「同じ人物」を探す
- Lua：`unit_origin(u)`（本人も写しも元の人材 ID。人材でなければ ""）、`unit_is_copy(u)`（写しなら true）。今の `unit_person(u)` は**本人だけ**（写しは ""）のまま。
- `select_units` に2つの欄を足す：`origins = {"人材ID", ...}`（本人と写しのどちらも当たる）、`same_origin = u`（u と同じ人物の、u 以外）。C++ の対象選びの絞り込み（§7）。技の欄 `target` には今回足さない（Lua だけ）。
- 合図「触れた」の `origin`・`same_origin`（BATTLE-HOOKS §2.4）は、`origin_of(unit)` に写しの元を足すだけで写しにも効く（S3）。

### 2.5 作者の例（並行世界の同一人物）を部品で作る
```json
"paradox_touch": {"name": "同一人物の反発", "kind": "passive",
  "hooks": [{"on": "触れた", "same_origin": true, "distance": 1, "times": 1,
             "lua": "unit_damage(hook_unit(), 99999)\nunit_damage(hook_other(), 300)"}]}
```
- 敵の技 `other_self` が `hero_a` の写しを `hero_a` のそばに呼び、`grant` で `paradox_touch` を付ける → 写しが元の本人（同じ人物）に1マスまで近づいた刻みに、合図「触れた」→ 写しは即死、本人に 300 のダメージ。Lua で書くなら §6 の例。

## 3. 狙われない（状態）
- 状態の定義（`effect_defs`）に欄 `untargetable: true` を足す（`effect_data.gd` の `EFFECT_DEFAULTS` に false）。付け方は今の状態と同じ：常に効く技の `statuses`（BATTLE-HOOKS §2.1、時間で切れない）、補助の技の `status`（`duration_sec: 30` なら30秒）、Lua の `status_apply`。
- 効き目（§15-7）：
  - 敵が**狙いに選ばない**（自動の狙い・プレイヤーの攻撃の指示・対象選びの `side: "enemy"` 側・Lua の `select_units` で使い手と違う陣営のとき）。
  - 範囲の技・設置技・貫く弾が通り道で当たるのは今のまま当たる。味方の補助・回復は今のまま届く。
  - 狙われている最中にかかったら、相手は次の狙い直しで外す。
- 例：召喚物に付ければ「憑りついた霊」のように、相手から狙われずに戦える。

## 4. 変身
```lua
transform(u, {unit = "dragon", skill = "dragon_breath", scope = "battle"})
```
- 人材（と番号・部隊・状態・経験値）を保ったまま、兵種（見た目と能力）と攻撃の技を替える。体力は今の割合を保つ（`transform_unit` と同じ）。
- `unit`：兵種 ID（省略＝今の兵種のまま）。`skill`：攻撃の技 ID（省略＝今の技のまま、`""`＝技なし）。常に効く技（§5 の passives）はそのまま持っていく。
- `scope`：`"battle"`（既定）／`"permanent"`（人材の本人の隊長だけ。§5.3 と同じ扱い。今の覚醒の `persistent` と同じ戦果 `awakenings` に入れ、**今と同じく隊長が生き残ったときだけ**戦略へ反映）。
- 受け付けない（false）：倒れた人・建物・召喚物（写しを含む。C++ の今の決まり）・同じ姿・その場所を歩けない動き方。
- 適用は要求として Lua の後に行い、後から型を足す（§8）→ `native.transform_unit` → `_sync_unit_info` → 表示に知らせる（`sim` の新しい signal `unit_form_changed(unit)`。`main.gd` が今の `view.on_unit_awakening(unit)` につなぐ）。
- 巻き戻し：§9。

## 5. 技の付与・コピー・削除（奪う）

### 5.1 戦闘の中の「技の持ち方」
- ユニットごとに GDScript の係（新規 `scripts/battle_unit_skills.gd`）が持つ：
  ```gdscript
  {"base": 兵種ID, "attack": 攻撃の技ID（"" = 兵種の普通の攻撃）, "passives": [常に効く技ID, ...]（最大 8）, "person": 人材ID（無ければ ""）}
  ```
  出撃時に人材の `battle_skill` から作る（`passive` の技なら `attack` は ""、`passives` に入る）。
- 攻撃の技の付け替え＝**型の付け替え**（`base`＋`attack`＋本人の補正の型を §8 で用意して `transform_unit`）。常に効く技の付け外し＝係の一覧だけ（合図はその場で効き始め・止まり、`statuses` をかける・外す）。
- 攻撃の技は**1つだけ**（今の人材と同じ）。攻撃の技を付与すると、前の攻撃の技は**置き換わる**。

### 5.2 Lua（範囲を省略すると `"battle"`）
```lua
ok = skill_grant(u, "fireball", "battle")        -- 付ける（攻撃の技なら置き換え、常に効く技なら一覧に足す）
ok = skill_remove(u, "fireball", "battle")       -- 外す（攻撃の技なら兵種の普通の攻撃に戻る）
ok = skill_copy(from, to, "battle" [, "技ID"])    -- from の技を to に付ける（技ID 省略 = from の攻撃の技）
s = unit_skills(u)                               -- {attack = "技ID" か nil, passives = {...}}
-- 奪う例：敵の攻撃の技を味方に渡す
local s = unit_skills(foe)
if s.attack and skill_copy(foe, ally, "battle") then skill_remove(foe, s.attack, "battle") end
```
- 要求として貯め、Lua が正常に終わった後に書いた順に適用。戻り値は「受け付けた」（技 ID が作品にある・相手が生きている・範囲の決まりに合う）。適用で失敗したら（型の上限・召喚物への攻撃の技など）技ごとに1戦闘1回警告。
- 受け付けない：建物。召喚物（写しを含む）への**攻撃の技**の付与・削除（C++ の `transform_unit` が召喚物を拒むため。常に効く技は付けられる）。
- 1回の実行の上限：技の要求 16 件。呼べる場所：命・補・印・合（合図）。戻る直前の Lua では「消える要求」として捨てる（BATTLE-REWIND-PARTS §1.2 と同じ）。
- 範囲の名前：`"battle"`／`"permanent"`（日本語の `"戦闘中"`／`"ずっと"` も読む）。

### 5.3 ずっと残る（`"permanent"`、段階 S6、§15-2 の返事の後）
- おすすめ案（§15-2 の案1）：人材に**常に効く技の一覧 `battle_passives`**（省略可、最大 8）を足し、人材の戦闘の技を「攻撃の技 `battle_skill`（今のまま）＋常に効く技の一覧」にする。
- 戦闘の中では `permanent` も `battle` と同じにすぐ効く。加えて係が人材ごとの「戦闘の後の形」`{"battle_skill": ID か "", "battle_passives": [...]}` を記録する。
- 受け付けるのは、本人の人材の隊長だけ（写し・兵・召喚物は false）。
- 戦闘が終わると `strategy_battle.gd` が戦果 `skill_changes`（人材 ID → 形）に入れ、`core.gd` が人材の `battle_skill`・`battle_passives` を書き換える。**倒れた人材にも反映**（§15-3）。
- 戦略の保存：人材の辞書に `battle_passives` が増えるだけ（無ければ空として読む）。保存の `version` は 1 のまま（古い保存はそのまま読める）。読み込みで知らない技 ID は捨てて警告。
- `squad_authoring.gd` の `apply_person` が `battle_passives` を部隊へ渡し（`leader_passives`）、戦闘側が出撃時に係へ入れる。人材の編集画面（`scenario_person_editor.gd`）に一覧を出す（S7）。
- 巻き戻し：`permanent` の付与・削除・変身は**区切り**にする（今の覚醒と同じ）。

## 6. Lua の関数（案と理由）
| 関数 | 形 | 理由 |
|---|---|---|
| `summon_unit{...}` | `unit`＝兵種 ID **か兵種 ID の配列**（配列なら並べた兵種を順に、それぞれ `count` 体）・`count`（1〜12、既定 1）・`squad`・`place`（`"caster"`／`"point"`／`"near"`）・`x`・`y`（`point` のとき、マス単位）・`near`（`near` のときのユニット番号）・`follow = {unit = u, radius = r}`・`seconds`・`vanish_with_caster`・`level = {percent = 20}`／`{fixed = n}`・`side`（`"ally"`★／`"enemy"`／`"neutral"`、§1.3）・`grant = {...}`。**出たユニット番号の配列を返す**（出た順） | 作者の図の形（兵種・場所・数・部隊・付いていく・秒数 → 出た ID の一覧）。選び方（`pick`）は持たず、`pick_random` などで選んだ配列を渡す（組み合わせで作る方針。作者決定 2026-12-12） |
| `summon_person{...}` | `person`＝人材 ID **か人材 ID の配列**（配列なら並べた全員を1人ずつ、並べた順に。重なりは重なった数だけ呼ぶ。空の配列は何もせず空を返す）と、`summon_unit` の `squad`・`place`・`x`・`y`・`near`・`follow`・`seconds`・`vanish_with_caster`・`side`・`grant`。`level`・`count` は無い。**出た写しの番号の配列を返す** | 人材と兵種では強さの決め方が違うので関数を分ける。誰を呼ぶかは `find_persons`・`pick_random` で選ぶ（LUA-QUERY-FUNCTIONS） |
| `summon_count{what, by, span, unit, skill}` | §1.4 B。整数を返す（読むだけ） | ⑨ B。数え方を作者が Lua で自由に組めるように |
| `summon_limit_add(u, n, {what, skill})` | §1.4 C。要求。受け付けたら true | ⑨ C。状態を作らずに上限を足し引きできるように |
| `transform(u, {unit, skill, scope})` | §4。受け付けたら true | 覚醒と同じ部品を Lua から使う |
| `skill_grant`・`skill_remove`・`skill_copy`・`unit_skills` | §5.2 | 「分野_動作」の名前。奪うは2つの組み合わせで書ける（専用の関数を増やさない） |
| `unit_origin`・`unit_is_copy` | §2.4 | 「同じ人物」を読む |
| `select_units` の `origins`・`same_origin` | §2.4 | 今の対象選びに絞り込みを1つ足すだけ |
- **召喚は要求ではなく、その場で出す**（出た番号をすぐ返し、同じ Lua の続きで `skill_grant`・`watch` に渡せるようにするため）。その後で Lua が誤りで止まっても、出た召喚物は消さない（ほかの要求は今どおり捨てる）。これは作者向けの一覧に書く。
- 召喚の呼び出し：1回の実行で 4 回、合わせて 24 体まで。使い手ごとの同時の数は 24（`SUMMON_ALIVE_MAX`）まで。使い手は `hit_attacker()`。召喚物は召喚できない（今と同じ）。⑨ A の `limits` は見ない（§1.4。数えには入る）。
- 呼べる場所：命・補・印・合。戻る直前の Lua には置かない（戻るとユニットが消えるため）。`summon_count` は発動条件の Lua でも読める（§1.4）。
- 1回の呼び出しで配列が上限（1回 24 体）を越えたら、並べた順に上限まで出して残りは出さず、1戦闘1回警告。一覧（写し元）に無い人材 ID は飛ばして1戦闘1回警告。
- 写しを使う例（作者の例を Lua で）：
  ```lua
  local copies = summon_person{person = "hero_a", place = "near", near = hit_target(), seconds = 0}
  for _, c in ipairs(copies) do skill_grant(c, "paradox_touch", "battle") end
  ```

## 7. C++ の最小の追加（段階 SA）
- 調べた結果、使い手のそば以外へ出す・使い手の部隊に入れる・倒れた扱いにせず消す・つなぐ範囲・同じ人物の絞り込み・狙われないは、今の C++ だけではできない（§0）。次だけ足す。
```cpp
// battle_core.h
enum EventType { ..., EV_ENDURE = 8, EV_SUMMON_DUE = 9 };     // a=使い手 cast_profile=技の型（BATTLE-HOOKS の HA の後の番号）
struct SummonWave { ... bool deferred = false; };            // true：溜めの後、出さずに EV_SUMMON_DUE を出す
struct EffectDef { ... bool untargetable = false; };          // 狙われない
struct Unit { ... int origin = -1; };                          // 元の人材の番号。途中保存に書かない（GDScript が復元のたびに入れ直す）
struct Squad { ... int leash_unit = -1; float leash_radius = 0;      // 同上（GDScript が入れ直す）
               bool cpu_always = false; };                          // 陣営の auto_team に関係なく CPU が動かす（⑧ enemy・neutral）。同上
struct TargetSpec { ... std::vector<int> origins; int same_origin_of = -1; };   // 小さい順に並べて渡す
int  summon_units(int source, const std::vector<int> &types, Vec2 center, bool join, int team,
                  std::vector<int> &out);    // 部隊番号、失敗 -1。team は 0〜2（⑧）
bool dismiss_unit(int unit);                 // 死亡の通知なしに外す（隊長なら部隊の次の人を隊長に）
bool set_unit_origin(int unit, int origin);
bool set_squad_leash(int squad, int unit, float radius);   // unit -1 で外す
bool set_squad_cpu_always(int squad, bool on);
int  rng_index(int count);                   // 戦闘の乱数で 0〜count-1（count <= 0 なら -1、乱数を引かない）。召喚そのものは使わない。LUA-QUERY-FUNCTIONS の Q4（pick_random・random_int）が使う
// battle_native.cpp：発動条件の Callable に7つ目の引数「使い手の番号 caster.id」を足す（⑨ A・B。:821 付近）
```
- `summon_units`：刻みの外から呼ぶ。中心 `center` のまわりで今の `summon_positions` と同じ探し方（中心だけ替える。今の召喚の結果は変えない＝今の関数は中心に使い手の位置を渡すだけにする）。`join` が偽なら新しい部隊（先頭が隊長、陣営は引数 `team`、向きは使い手の向き）、真なら使い手の部隊の兵として足し隊列を並べ直す（`join` は `team` が使い手と同じときだけ。違えば -1）。どれも `summon_source = source`・`summon_alive` を増やす（陣営が違っても呼び手の数に入る）。足場・効果は `deploy_reserve` と同じに入れる。勝敗の後・使い手が範囲外・`team` が 0〜2 の外は -1。**`deploy_reserve`（team 0・1 だけ :262）と `withdraw_squad`（:3223）は変えない**。新しい部隊は `add_squad`（team 2 も受け付ける。`structures.gd` :82 が今も使う）で作る。
- `cpu_always`：CPU が命令を出す3か所（`battle_core.cpp` :837・:868・:1294）の `auto_team[sq.team]` を `(auto_team[sq.team] || sq.cpu_always)` にする。`auto_team` は変えない（`auto_team[2]` を true にすると地図の team 2 の部隊も動くため）。
- 発動条件の門：`battle_native.cpp` の `casts.evaluate` が `cast_eval.call(profile, tick, caster.hp, caster.max_hp, hp, max_hp, caster.id)` を呼ぶ。**後方互換**：6引数の Callable を渡す既存の呼び元が5つある（`scripts/strategy/combat_skill_editor.gd`:426、`scripts/strategy/projectile_volley_preview.gd`:126、`tests/check_projectile_arc.gd`:92、`tests/check_orbiting_skill.gd`:108、`tests/check_piercing_rehit.gd`:106）。そのため C++ 側で `cast_eval.get_argument_count() >= 7` のときだけ7つ目を渡し、それ以外は今まで通り6引数で呼ぶ。GDScript の `_evaluate_skill_cast_lua` は7つ目を既定 -1 の引数で受ける。古いライブラリ（C++ が7つ目を渡さない）や6引数の Callable では使い手の番号が -1 のままになり、⑨ を調べられないので、`limits` を持つ技は使わず1戦闘1回警告。
- `dismiss_unit`：`deactivate_unit` と同じ後始末（`summon_alive` を減らす）をして `alive = false`。`EV_DEATH` は出さない。隊長なら `promote`。
- `deferred`：`resolve_summon_waves` で数の計算の前に `EV_SUMMON_DUE` を出して次へ。`deferred` の無い型は今と同じ。
- `untargetable`：通常の計算で `active` から求めて「狙いに選ばない」に使う（§3 の場所：狙いを探す所 :798 付近、命令の狙い、`select_targets` の敵側）。保存には新しい値を書かない（`active` は保存済み）。
- `origins`・`same_origin_of`：`select_targets` の絞り込みに足す（二分探索）。`origin < 0` の人は当たらない。
- `leash`：部隊の隊長がつないだ先から `leash_radius` より遠ければ、敵を追わずにつないだ先へ戻る（今の `update_follow` と同じ動き方）。近ければ普通に戦うが、新しく狙う相手はつないだ先から `leash_radius ＋ 射程` 以内だけ。つないだ先が倒れたら外す。
- 途中保存（`battle_checkpoint.cpp`）は**変えない**（VERSION 29 のまま。`Squad` は :202 で欄を並べて保存しているので、新しい欄はそこへ足さない）。`origin`・`leash`・`cpu_always` は GDScript が持つ表（係 `battle_summons.gd` の召喚物の表）から、復元（途中保存の読み込み・巻き戻し・検査用の候補）のたびに、次の刻みの前に全部入れ直す（技の封印 `skill_sealed` と同じやり方）。`auto_team[0〜2]` は今のまま保存される（変えない）。
- `add_unit_type` を `begin` の後に呼んで、`transform_unit`・`summon_units` で使えること、チェックポイントの往復（型の数が多い側で読む）を `core_tests` で確かめる（§8 の前提）。
- `SConstruct` は変えない。`.so`・`.dll` を作り直して同梱し、作者に Windows での起動確認を頼む。古いライブラリ（`has_method("summon_units")` が偽）では `summon` の欄・人材を呼ぶ技・狙われない・つなぐ・⑧の敵／中立・⑨を使わず、技は今の道で動く（人材を呼ぶ技は出さない）。1戦闘1回警告。

## 8. 後から型を足す（段階 S1、共通の土台）
- 理由：人材を呼ぶ（候補が多い）・技の付与（Lua でどの技を付けるか前もって分からない）・Lua の変身は、戦闘の始めに全部の組を登録すると数が爆発する。必要になった組だけ足す。
- `battle_sim.gd` に1つ：
  ```gdscript
  # 兵種ID＋攻撃の技ID＋人材ID（本人の補正があるときだけ）の型の番号。無ければ作って足す。足せなければ -1。
  func form_type(unit_id: String, skill_id: String, person_id: String) -> int
  ```
  - 作り方は今の `_register_awakenings` と同じ（`_awakening_squad` の形の仮の部隊 → `_leader_motion_types`）。同じ鍵は同じ番号。
  - 足したら、型ごとの表（`types`・`type_ids`・`motion_rigs`、発動条件・命中時・印・戻る直前・合図の Lua の登録、Lua のマスク、補助の技の設定、`structures` の型の表）を全部同じ長さに伸ばす。
  - 1戦闘 128 件まで（超えたら -1、1戦闘1回警告）。
  - 記録 `_late_types: Array`（`[兵種ID, 技ID, 人材ID]` を足した順）。
- 途中保存：`late_types` を payload に入れ、読み込みでは**C++ の状態を入れる前に**同じ順で足し直す（C++ の検査が型の番号の範囲を見るため）。検査用の候補（`candidate._restore_checkpoint_state`）でも同じ順。
- 巻き戻し：型は増えるだけなので戻さない（古い状態のユニットは古い番号の型を使う）。
- 表示：`battle_view.gd`・`rig_battle_view.gd` が型の番号から絵を引く所が、後から足した型でも動くことを確かめ、要るなら `sim` の signal `types_added(first, count)` で読み足す。
- 担当の目安：architect（途中保存と型の表の全部にかかわる共通の土台のため）。

## 9. 途中保存・巻き戻し

### 9.1 途中保存（ファイル）
- payload に**あるときだけ**次を足し、`version` を **10**（その時点の値＋1。合図の後なら 9 の次）にする：
  ```gdscript
  payload.late_types = [[unit_id, skill_id, person_id], ...]          # S1
  payload.summons = [{"unit", "source", "skill", "vanish_with_caster", "until", "leash_to", "leash_radius",
                      "player", "cpu_always"}, ...]                    # S2（cpu_always は部隊の印。復元で C++ へ入れ直す）
  payload.summon_counts = [[what, by, key, count], ...]                # S2。⑨ の uses・spawned の数え（battle の分）。what は "uses"／"spawned"、
                                                                       #   by と key は「skill：[使い手, 技ID]／caster：使い手／squad：部隊／side：陣営／field：0」。鍵の順に並べる
  payload.summon_limit_adds = [[unit, n, what, skill], ...]            # S2。Lua の summon_limit_add の分（適用した順）
  payload.origins = [[unit, person_id], ...]                           # S3（写しだけ）
  payload.unit_skills = [[unit, attack, passives], ...]                # S5（出撃時と違うユニットだけ）
  payload.permanent_skills = {person_id: {"battle_skill", "battle_passives"}}   # S6
  payload.lua_lasting_forms = [[person, unit, skill], ...]             # S5（Lua の permanent の変身）
  ```
- `alive` は保存しない（復元した召喚物の表から数え直す）。⑨ の `forever` の数え（戦略をまたぐ分）は戦闘の途中保存ではなく**戦略の保存**に置く。その形（人材ごと・勢力ごと・作品全体のどこに持つか、戦闘の結果でどう足すか）は **S6 で architect が決め**、ここの表と §5.3 に書き足してから作る。
- 読み込みの検査：番号の範囲外・知らない兵種／技／人材・件数の上限超え・重なり・`what`／`by` の知らない値・負の数は拒否（既存の `_checkpoint_error`）。読み込んだら `origin`・`leash`・`cpu_always` を C++ へ全部入れ直す。
- どれも無い戦闘は今の版のまま。今の照合値の試験は変わらない。

### 9.2 巻き戻し（BATTLE-REWIND §3.2 の表に足す分）
| 状態 | 扱い | 理由 |
|---|---|---|
| 召喚・写し | 今と同じ（ユニットが増えた刻みは区切り。戻っても召喚より前へは戻らない） | 今の決まりのまま |
| 戦闘中だけの技の付与・削除・変身（`battle`） | **戻る**（C++ の型は保存の写しで戻り、係の表も写しに入れる。戻った後に見た目を入れ直す） | §15-4。戦場の出来事なので、ほかのダメージと同じ |
| ずっと残る付与・削除・変身（`permanent`） | **区切り**（戻らない） | 戦略側に残る変更なので、今の覚醒と同じ |
| 召喚の係（消える時刻・つなぎ・`cpu_always`・⑨ の数え） | 区切りがあるので戻ることは無い。写しには入れない（`cpu_always`・つなぎは戻った後に C++ へ入れ直す） | — |
| ⑨ C の Lua の足し引き（`summon_limit_add`） | **戻らない**（時限の印と同じ） | 召喚の数えが戻らないので、上限の足し引きも合わせる |

## 10. エディター（段階 S7）
- スキルエディター：`scripts/strategy/combat_skill_editor.gd`（召喚の技の欄の下に部品を置く数行と、「召喚を追加」で ★ の `summon` を書く所）、**新規** `scripts/strategy/combat_skill_summon_panel.gd`（§1.1 の①〜⑨と `grant` の欄、人材を呼ぶ／兵種を呼ぶの切り替え、名指しの兵種・人材の選択（複数、並べ替えできる）、⑨ A の行の表（何を・誰ごと・いつまで・上限、最大 8 行。`forever` は S6 の後に出す））。条件・ランダムで選ぶ部品は作らない（Lua の探す関数・`pick_random` で書く。一覧に例を出す）。
- 状態の画面：`scripts/strategy/scenario_effect_editor.gd` に「狙われない」のチェックと「召喚の上限を足す」（⑨ C の `summon_limit`）の行。
- 人材の画面：`scripts/strategy/scenario_person_editor.gd` に常に効く技の一覧（S6 で案1になったときだけ）。
- 作者向けの一覧：`lua_author_reference.gd` に §6 の関数（`summon_count`・`summon_limit_add` と `side`、`unit_side` の 2＝中立を含む）、組み合わせの例「並行世界の同一人物」（作品名なし）・「敵の技を奪って味方に渡す」・「援軍の幻（探す関数で選んで呼ぶ）」・「並べた兵種からランダムに1種を呼ぶ（`pick_random`）」・「陣営の召喚物が5体未満のときだけ使える（`summon_count`）」。
- 見本：`data/strategy/b04_skill_sample/scenario.json` に技 3 件（霊を呼ぶ・写し身の召喚・同一人物の反発）と状態 1 件（狙われない）だけ。人材には付けない（今の見本の試験の編成と件数を変えないため）。

## 11. 段階（1 Issue・1 PR ずつ）と触るファイル

| 段階 | 目的 | 作業ブランチ（例） | 触るファイル（scope） | 依存 | 担当の目安 |
|---|---|---|---|---|---|
| SA C++ の最小の追加 | §7（⑧の `team` 引数・`cpu_always`、⑨の門へ使い手の番号を渡すことを含む） | `claude/summon-a-native` | `native/core/battle_core.h`・`battle_core.cpp`・`native/godot/battle_native.h`・`battle_native.cpp`・新規 `native/core_tests/summon_skills_native_test.cpp`・`bin/` のライブラリ | BATTLE-HOOKS の HA の取り込み後（同じファイル。HA と1つの PR にしてもよい）。LUA-QUERY-FUNCTIONS の Q4 がこの `rng_index` を待つ | architect。作者の Windows 起動確認 |
| S1 後から型を足す | §8 | `claude/summon-1-late-types` | `scripts/battle_sim.gd`・（要るときだけ）`scripts/battle_view.gd`・`scripts/rig_battle_view.gd`・新規 `tests/check_late_unit_types.gd` | SA、LUA-QUERY-FUNCTIONS の **Q4** の取り込み後（`battle_sim.gd`） | architect |
| S2 召喚の設定①〜⑨（⑨ は A・B・C、`span: "battle"` だけ）と summon_unit | §1（§1.3・§1.4 を含む）・§6 の `summon_unit`・`summon_count`・`summon_limit_add` | `claude/summon-2-options` | `scripts/combat_skill.gd`（`summon` の検査と型への写し、`deferred`・`limits`）・新規 `scripts/battle_summons.gd`・`scripts/battle_sim.gd`・`scripts/skill_hit_lua.gd`・`scripts/skill_cast_lua.gd`（`summon_count` を読む関数1つと、使い手の番号を受ける引数だけ）・`scripts/effect_data.gd`（`summon_limit` の欄だけ）・`scripts/battle_growth.gd`（§1.3 の経験値の決まりの1か所）・`scripts/main.gd`（`_player_owns_squad` の条件だけ）・（中立が描けないときだけ）`scripts/battle_view.gd`・新規 `tests/check_summon_options.gd`・新規 `tests/check_summon_unit_lua.gd`・新規 `tests/check_summon_limits.gd` | S1 | implementer（出る順番・陣営・途中保存は architect が確認） |
| S3 人材を呼ぶ（写し） | §2・§6 の `summon_person`・`unit_origin`・`unit_is_copy`・`select_units` の欄 | `claude/summon-3-person` | `scripts/person_query.gd`（`snapshot` に写しを作る欄を足すだけ）・`scripts/battle_sim.gd`・`scripts/battle_summons.gd`・`scripts/battle_hooks.gd`（`origin_of` に写しを足すだけ）・`scripts/skill_hit_lua.gd`・`scripts/combat_skill.gd`・新規 `tests/check_summon_person.gd` | S2（Q4 の `_person_snapshot`・`find_persons` を使う） | implementer |
| S4 狙われない | §3 | `claude/summon-4-untargetable` | `scripts/effect_data.gd`（`untargetable` の欄）・`scripts/battle_sim.gd`（C++ へ渡す1か所）・新規 `tests/check_untargetable_status.gd` | S3（`battle_sim.gd` の順。C++ は SA） | implementer |
| S5 戦闘中の技の付与と変身 | §4（`battle`）・§5.1・§5.2・§9.2 | `claude/summon-5-grant` | 新規 `scripts/battle_unit_skills.gd`・`scripts/battle_sim.gd`・`scripts/battle_rewind.gd`（写しに係の表を入れるだけ）・`scripts/skill_hit_lua.gd`・`scripts/main.gd`（`unit_form_changed` をつなぐ1か所）・新規 `tests/check_skill_grant_battle.gd`・新規 `tests/check_lua_transform.gd` | S4 | implementer（巻き戻しとの関係は architect が確認） |
| S6 ずっと残る変更と ⑨ の `forever` | §5.3・§4 の `permanent`・§1.4 の `span: "forever"`（保存の形は始める前に architect が §9.1・§5.3 に書き足す） | `claude/summon-6-permanent` | `scripts/battle_sim.gd`・`scripts/battle_unit_skills.gd`・`scripts/battle_summons.gd`（`forever` の数えを戦果へ）・`scripts/combat_skill.gd`（`forever` を受け付ける検査だけ）・`scripts/strategy/strategy_battle.gd`（戦果と、戦闘へ `forever` の数えを渡す）・`scripts/strategy/core.gd`（反映・保存・読み込みの検査）・`scripts/strategy/squad_authoring.gd`（`leader_passives`）・新規 `tests/check_permanent_skill_change.gd`・新規 `tests/check_summon_limits_forever.gd` | S5・LUA-QUERY-FUNCTIONS の Q5（`battle_sim.gd` の順）・Q3（`core.gd`）、**§15-2・§15-3・§15-8 の作者の返事**（返事が無ければ後に回す） | architect（保存の形にかかわる） |
| S7 エディター・一覧・見本 | §10 | `claude/summon-7-editor` | §10 のファイル・新規 `tests/editor_summon_options.gd`・新規 `tests/check_summon_sample.gd`・`tests/editor_lua_author_reference.gd`（件数の更新だけ） | S5（人材の画面の部分は S6）・LUA-QUERY-FUNCTIONS の Q6（`lua_author_reference.gd`） | implementer |

- 段階の番号は行う順（S4 は以前の案では S1 より前だったが、番号と順番をそろえるため S3 の後に移した。中身は同じ）。3本をまとめた順番は LUA-QUERY-FUNCTIONS §11。
- 各 PR は reviewer の独立レビューの後、作者または指名された取り込み担当が取り込む。`battle_sim.gd` を触る段階は1つずつ順に行う。

## 12. 合格試験（headless。入力の試験は `root.push_input` で本物のマウス・キーを流す）

### SA（`native/core_tests/summon_skills_native_test.cpp`）
1. `summon_units`：中心を使い手から離した所に出る。`join` で使い手の部隊の兵になり隊列が並び直る。`summon_source`・`summon_alive` が増える。勝敗の後は -1。今の召喚の技（`deferred` 無し）の出る場所・番号・結果が変更前と同じ。
2. `deferred`：溜めの後に `EV_SUMMON_DUE` が1つ出てユニットは増えない。
3. `dismiss_unit`：`EV_DEATH` が無く、`summon_alive` が減り、隊長なら次の人が隊長になる。
4. `untargetable`：敵の自動の狙い・命令の狙い・敵側の対象選びに入らない。範囲の技には当たる。味方の補助は届く。外れたら狙われる。
5. `origins`・`same_origin_of` の絞り込み。`origin` と `leash` はチェックポイントのバイト列に入らない（VERSION 29 のまま）。
6. `leash`：半径の外では戻り、中では戦い、つないだ先が倒れたら外れる。
7. `begin` の後に足した型で `transform_unit`・`summon_units` ができ、チェックポイントを往復できる。`rng_index` は同じ種で同じ。
8. 中立（`team` 2）：`summon_units(..., team = 2)` で新しい部隊が出る（`deploy_reserve` が team 2 を拒むのは今のまま）。`cpu_always` を立てると `auto_team[2]` が false のままで CPU が青・赤の部隊を狙って動き、地図に置いた team 2 の建物でない部隊は**動かない**。青・赤の CPU が中立の部隊に向かう（`battle_core.cpp`:837／:841 で番号の違う部隊を敵とみなすため。意図どおり）。中立の召喚物は、地図の建物でない team 2 の物を狙わない（同じ team なので）。青・赤どちらの範囲の技も中立に当たり、中立の範囲の技も青・赤に当たる。`select_targets` で青から見て中立は敵、中立から見て青・赤は敵。`check_end` は中立を数えない（青・赤が全滅すれば中立が残っていても勝敗が決まる）。`join` で陣営が違うと -1、`team` 3 は -1。`cpu_always` はチェックポイントのバイト列に入らず、`auto_team` の保存は今のまま。`team` 1 − 使い手（敵）の部隊も `cpu_always` で動く。
9. 発動条件の Callable に7つ目の引数（使い手の番号）が渡る。**6引数の Callable（上の既存5か所）も今まで通り動く**（`get_argument_count()` が 7 未満なら6引数で呼ぶ）。
10. 既存の core_tests と照合値が変わらない。

### S1（`tests/check_late_unit_types.gd`）
1. `form_type` で足した型に `transform_unit` でき、同じ鍵は同じ番号。足した型の命中時の Lua・合図が動く。129 件目は -1 と警告1回。
2. 途中保存：足した型のある戦闘を保存→読み込みで、同じ型の番号・同じ結果で続く。足していない戦闘は今の版のまま。
3. 巻き戻しの前後で、足した型を使うユニットの姿が正しい。

### S2（`tests/check_summon_options.gd`・`tests/check_summon_unit_lua.gd`・`tests/check_summon_limits.gd`）
1. 互換：`summon` の欄の無い今の召喚の技が、変更前と同じ刻み・同じ場所・同じ結果（`check_summon_wave` も通る）。`alive_cap` で止まる刻みも変更前と同じ（⑨ の読み替えで今の動きが変わらない）。`side` を使わない戦闘の経験値が変更前と同じ。
2. ①：データの `unit: ["a", "b"]`・`count: 2` と `summon_unit{unit = {"a", "b"}, count = 2}` は、どちらも a を2体・b を2体の順に出し、戦闘の乱数を引かない。`pick`・`units` の欄は誤り。`summon_unit{unit = pick_random({"a", "b", "c"}, 1)}` が同じ種で同じ兵種を出す（Q4 の後）。
3. ②：`join` は使い手の部隊に入る。`new_player`：人材プレイで、自分の人材の召喚した部隊をクリックで選べ、`new` では選べない（入力は本物のクリック。`tests/check_summon_options.gd` の後半を描画ありで動かす）。
4. ③：つないだ先から半径の外へ出ない（敵を追っても戻る）。
5. ④：使い手が倒れた刻みに消え、撃破の経験値・合図「倒れた」が出ない。`seconds` の刻みに消える。`vanish_with_caster: false` なら残る。
6. ⑤：使い手 Lv30・20％で Lv6 の能力。`fixed` の値。成長の無い戦闘でも部隊のレベルで決まる。
7. ⑥：狙った相手のそば・指定の人材のそば・居なければ使い手のそば。
8. `summon_unit`：出た番号の配列が返り、同じ Lua で `skill_grant`・`watch` に渡せる。上限（1回 4 回・24 体）とエラー。Lua が後で誤りで止まっても出たユニットは残る。
9. ⑧ `side`（データと Lua の両方）：`ally` は今と同じ。`enemy` は相手の陣営に出て CPU が動かし、プレイヤーの陣営に出てもクリックで選べない（本物のクリック）。`neutral` は `unit_side` が 2、青・赤の両方を攻撃し両方から攻撃される、勝敗に数えない、ギミックの `unit_count(0)`・`unit_count(1)` に入らない、合図「敵を倒した」が中立の撃破でも中立による撃破でも出る、地図に置いた team 2 の部隊は動かないまま。中立・敵の召喚物が呼び手の陣営を攻撃しても呼び手に経験値が入らず、相手の陣営を攻撃すると入る。`join` と `side: "enemy"` の組は誤り。途中保存・巻き戻しの後も `cpu_always` が効いている。
10. ⑨ A：`uses`×`caster`×3 で4回目は発動しない（溜め・待ち時間・合図「技を使った」が起きない）。`spawned` の残りで出る数が切られる。`alive`×`side`・`squad`・`field` で、ほかの人の召喚物も数える。`max` を能力から（`level`・`atk`）。行が2つあるときは両方を満たすときだけ。`forever` は S2 では誤り。`limits` の無い技は無制限（`alive_cap` だけ）。Lua の `summon_unit` は A を見ないが数えに入る。
11. ⑨ B：`summon_count` を発動条件の Lua と命中時の Lua で読め、A と同じ数を返す。古いライブラリ（7つ目の引数が無い）では `limits` の技を使わず警告1回。
12. ⑨ C：状態の `summon_limit`（`add: 2`、重ね数 2 で +4）で上限が上がり、状態が切れると戻る。常に効く技の `statuses` でかけた分は戦闘中ずっと効く。`summon_limit_add(u, -1)` で下がり、0 未満にはならない。巻き戻しで Lua の足し引きは戻らない。
13. 途中保存：`uses`・`spawned` の数え（誰ごと）・Lua の足し引き・`cpu_always` が保存→読み込みで続きから同じに効く。壊れた数え（知らない `by`・負の数）は拒否。

### S3（`tests/check_summon_person.gd`）
1. 名指しの写しが、その人材の兵種・技・レベル・補正で出る。戦闘に本人がいてレベルが上がっていれば、その値。
2. 写しの `unit_person` は ""、`unit_origin` は元の ID、`unit_is_copy` は true。本人は `unit_origin` が自分の ID。
3. `select_units{origins = {...}}` が本人と写しの両方を、`same_origin = u` が u 以外の同じ人物を返す。
4. 勝ち条件「その人材を倒す」は写しを倒しても成立しない。戦果に写しは入らず、戦略側の人材が変わらない。
5. 配列：`summon_person{person = {"a", "b"}}` で2人が並べた順に出て、番号の配列が返る。`find_persons`・`pick_random` で選んだ配列をそのまま渡せ、同じ種で同じ人が出る。一覧に無い ID は飛ばして警告1回。24 体を越える配列は上限まで出して警告1回。データの `persons: ["a", "b"]` なら並べた全員が出る（`count` が人数と違えば誤り）。`side: "enemy"` で本人の写しが相手の陣営に出る。
6. 作者の例：`other_self`＋`paradox_touch` で、写しが本人に1マスまで近づいた刻みの次に、写しが倒れ、本人に 300 のダメージ（合図「触れた」）。途中保存から再開しても同じ。

### S4（`tests/check_untargetable_status.gd`）
- 補助の技の30秒の状態・常に効く技の状態・Lua の `status_apply` の3通りで、敵に狙われず、30秒で切れたら狙われる。`effect_data.gd` の検査で `untargetable` が真偽以外なら誤り。

### S5（`tests/check_skill_grant_battle.gd`・`tests/check_lua_transform.gd`）
1. 攻撃の技の付与で型が替わり（その技で攻撃する）、削除で兵種の普通の攻撃に戻る。常に効く技の付与で合図と状態が効き始め、削除で止まる（状態も外れる）。
2. 奪う例：敵の攻撃の技が味方に移り、敵は普通の攻撃になる。召喚物・写しへの攻撃の技は false、常に効く技は付けられる。
3. 戦闘が終わると戦果・戦略側の人材は変わらない（`battle`）。
4. 巻き戻し：保存の後の付与・変身が、戻った後に元へ戻り、見た目も戻る。途中保存の往復で同じ。
5. `transform`：兵種・技が替わり、体力の割合・番号・状態・経験値が残る。倒れた人・召喚物は false。

### S6（`tests/check_permanent_skill_change.gd`）
1. `permanent` の付与・削除・変身が戦闘の後に人材の `battle_skill`・`battle_passives`（変身は `leader` も）へ反映され、倒れた人材にも反映される（§15-3 の答えで変える）。変身は今の覚醒と同じく生き残ったときだけ。
2. 戦略の保存→読み込みで残り、古い保存（`battle_passives` 無し）も読める。知らない技 ID は捨てて警告。
3. `permanent` は区切りになる。写し・兵には false。
4. `check_strategy` の照合値が、この機能を使わない作品で変わらない。
5. ⑨ `forever`（`tests/check_summon_limits_forever.gd`）：`uses`×`caster`×`forever`×2 の技を、2つの戦闘で1回ずつ使うと3つ目の戦闘では使えない。戦略の保存→読み込みで数えが残り、古い保存（数えの無いもの）も読める。`battle` の行は戦闘ごとに0から。

### S7（`tests/editor_summon_options.gd`、描画あり・本物の入力。`tests/check_summon_sample.gd`、headless）
1. 「技を追加 ▾」→「召喚を追加」を実クリック → ★ の値の `summon` が入る。①〜⑨をクリックとキーで変え（⑨ は行の追加・削除を含む）、保存→読み直しで残る。人材を呼ぶに切り替えると兵種の欄が隠れ、名指しの人材を選べる。今の召喚の技（`summon` 無し）を開いても、欄を触るまで書き換わらない。
2. 状態の画面で「狙われない」と「召喚の上限を足す」を入れて保存できる。
3. 見本の3件が `valid`、見本の作品の今の試験の編成・件数が変わらない。一覧の例の本文が組み立てられる。

### 全段階の回帰
`check_summon_wave`・`check_summon_skill_editor`・`editor_summon_battle_view`・`editor_summon_cast_lifecycle`・`editor_summon_skill_particles`・`check_native_person_transform`・`check_battle_awakening_scene`・`check_lasting_awakening`・`check_awakening_keeps_person_bonuses`・`check_battle_hooks`・`check_battle_hooks_state`・`check_battle_timers`・`check_battle_rewind`・`check_battle_rewind_lua`・`check_target_select_lua`・`check_ally_buff_skill`・`check_battle_checkpoint`・`check_b04_skill_sample`・`editor_lua_author_reference`・`check_battle_person_query`・`check_lua_list_lib`・`check_growth_lua`・`check_battle_objectives_2`・`check_strategy`（照合値 `9d4e0516a15f36f1` が変わらない）。結果は成功／失敗の数と失敗の抜粋だけを PR に書く。

## 13. 今回作らないもの
- 召喚物（写しを含む）の変身と、召喚物への攻撃の技の付与（C++ の今の決まり。常に効く技は付けられる）。
- 写しが兵を連れてくること（§15-5）。
- 1人が攻撃の技を2つ以上持つこと（技を切り替える仕組みが要る大きな設計。別の Issue）。
- 召喚・変身・付与の専用の絵・音（今の召喚の粒子と状態の色で見せる）。
- イベント（会話）から付与・変身すること（Codex のイベントエディターの作業の後。合図の H6 と一緒に）。
- 召喚物を戦闘の後に残すこと（原作どおり残らない）。
- 召喚の技のデータに「ゲーム中の人材から条件で選ぶ」欄（以前の `person_pool`）と「並べた中からランダム・順番に回す」欄（以前の `pick`）。探す関数・`pick_random` で書く（作者決定 2026-12-12）。
- `auto_team[2]` を変えること・中立を数えるギミックの欄・中立の勝ち条件（§1.3）。

## 14. おすすめで決めた点（作者は後で見直せる）
1. **今の召喚の技は変えない**（`summon` の欄が無ければ今と同じ。消えない・兵種の素の強さ）。新しく作る技だけ ★ の値。保存済みの作品の戦闘が急に変わらないようにするため。
2. **拡張した召喚は「C++ が時刻を決め、GDScript が出す」**。選び方・強さ・消える時刻を1か所（`battle_summons.gd`）にまとめ、C++ の変更を小さくする。
3. **人材を呼ぶのも `summon_wave` の中の欄**（新しい種類を作らない）。出し方・数・溜めが同じため。
4. **写しは C++ では「人材なし（person = -1）＋元の人材（origin）」**。勝ち条件・戦果が写しで誤って動かないため。
5. **召喚は Lua の中でその場で出す**（出た番号を返すため）。
6. **技の付与は「型の付け替え」**（攻撃の技）と「係の一覧」（常に効く技）に分ける。攻撃の技は今の人材と同じく1つだけ。
7. **後から型を足す土台（S1）**を先に作る。人材を呼ぶ・付与・Lua の変身の3つで使う。
8. **`origin`・`leash` は C++ の保存に入れず、GDScript が入れ直す**（技の封印と同じ。C++ の保存の版を上げない）。
9. **召喚は選び方を持たない**（作者決定 2026-12-12）。技のデータの `unit`・`persons` も Lua の `summon_unit`・`summon_person` も、ID 1つか配列を受け取り、並べた全部を出す。ランダム・条件で選ぶのは探す関数・`pick_random`（「組み合わせで作る」）。召喚は戦闘の乱数を引かない。
10. **中立は C++ の team 2 をそのまま使い、CPU に動かすのは部隊ごとの印 `cpu_always`**（`auto_team[2]` は地図の team 2 の部隊も動かすため変えない）。印は C++ の保存に入れず GDScript が入れ直す（VERSION 29 のまま）。
11. **召喚物の経験値は「呼び手から見て敵」の分だけ**呼び手に入れる（敵・中立の召喚物が呼び手の味方を攻撃して、呼び手が育つのを防ぐ）。
12. **⑨ A は発動の前（発動条件の門）と出す時の2回調べる**。使えない技で溜め・待ち時間を使わない（今の `alive_cap` と同じ感覚）。
13. **⑨ C の Lua の足し引きは巻き戻しで戻らない**（召喚の数えが戻らないのに合わせる）。

## 15. 作者に相談したい点（おすすめ付き。おすすめ案で書いてある）
- 作者にまとめて聞く点は LUA-QUERY-FUNCTIONS §16（ここの 2〜5・7・8 を含む）。ここの 6・9 はおすすめのまま進める。
1. （**作者決定 2026-12-12** のため相談から外した）召喚の設定①〜⑨は全部を技ごとに選べるようにし、★を初期値にする。⑧は味方・敵・中立（中立は team 2）、⑨は A＋B＋C。
2. **ずっと残る技の変更の、戦略側の保存の形**
   - 案1（おすすめ）：人材の戦闘の技を「攻撃の技 `battle_skill`（今のまま1つ）＋常に効く技の一覧 `battle_passives`（新しい欄、最大 8）」にし、ずっと残る変更はこの2つを書き換える。保存は欄が1つ増えるだけで古い保存もそのまま読める。合図の相談（BATTLE-HOOKS §12-2「攻撃の技と常に効く技を同時に持てない」、BATTLE-HOOKS.md の相談点2）もこれで解ける。
   - 案2：人材に「技の変更の記録」（`[{"op": "grant", "skill": ...}, ...]`）を足し、元の技と変更を分けて持つ。パワーアップを「元に戻す」イベントが作りやすいが、毎回記録を当てて今の技を計算するので、表示・CPU・戦闘の3か所で同じ計算が要る。
   - 案3：人材が攻撃の技も複数持つ（`battle_skills: [...]`）。戦闘の中で技を切り替える仕組みが要る大きな設計で、今回は勧めない。
3. **ずっと残る技の変更を、倒れた人材にも反映するか**：反映する（おすすめ。奪われた・授かった事実は倒れても残る）／今の覚醒と同じく生き残ったときだけ。※変身の `permanent` は今の覚醒と同じ（生き残ったときだけ）にしてある。
4. **戦闘中だけの技の付与・変身と巻き戻し**
   - 案1（おすすめ）：**戻る**（時間が戻ると、付けた技・変身も戻る）。戦場の出来事なので、ほかのダメージと同じ。巻き戻しの戻り先が動かない。
   - 案2：区切りにして戻らない（今の覚醒と同じ）。作りは簡単だが、技を付けるたびに巻き戻しの戻り先がその時まで進んでしまう。
5. **写しは兵を連れてくるか**：隊長1人だけ（おすすめ。「その人」を呼ぶ技として分かりやすく、出る数の計算も簡単）／本人と同じ兵も連れてくる。
6. **②「別の部隊でプレイヤーが指示」の意味**：今も、人材プレイでなければプレイヤー側の召喚物の部隊はクリックで指示できる。そこで「勝手に戦う★」＝今のまま、「プレイヤーが指示」＝人材プレイでも自分の人材が呼んだ部隊を指示できる、とした（おすすめ）。「勝手に戦う」を「指示もできない」にしたい場合は教えてほしい。
7. **「狙われない」の効く範囲**：狙い・対象選びから外れ、範囲の技・設置技には当たる（おすすめ。完全に無敵にならず、範囲の技で対抗できる）／範囲の技にも当たらない（完全に当たらない）。
8. **⑨ の `forever`（戦略をまたぐ数え）を誰ごとに持つか**：`skill`・`caster` は人材ごと、`squad` は隊長の人材ごと（部隊は戦闘ごとに作り直すため）、`side` は勢力ごと、`field` は作品全体に持ち、写し・兵種だけの召喚物の使い手（人材でない人）の `forever` の行は数えない（おすすめ。保存は戦略の保存の人材・勢力に欄が1つ増えるだけ）／`forever` は人材ごと（`skill`・`caster`）だけに絞る（作りが小さい）。S6 の前に決めたい。
9. **中立の召喚物の経験値**：呼び手から見て敵の分だけ呼び手に入れる（おすすめ。§1.3）／中立の召喚物は経験値を誰にも入れない。
- （以前の「人材のランダムの候補」は消した。作者決定 2026-12-12 により、召喚は候補・選び方の決まりを持たず、**ID（1つか配列）を受け取るだけ**にした。どれを呼ぶかは作者が `find_persons`・`pick_random` で書く。LUA-QUERY-FUNCTIONS §3・§5）
