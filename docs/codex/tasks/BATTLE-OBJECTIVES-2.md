# BATTLE-OBJECTIVES-2：勝ち条件の第2段・第3段（物を壊す・取る、区域を占領する）

- 元の要望：#1357 の順番4「勝ち条件 第2段・第3段（物を壊す・取る、区域を占領する）、目印を部隊・物に付ける編集UI、存在しない人材/目印の警告」。第1段は #1349（取り込み済み）。
- 作者の決定（変えない）：勝敗は勝ち／負けだけ。隊長が倒れても敗北にしない。相打ちは守り側の勝ち。指定は人材ID＋目印の名前。「特定ユニット討伐・拠点奪取・オブジェクト破壊／取得」を勝ち条件にしたい。
- 起点：`prototypes-02-09`。段階ごとに 1 Issue・1 PR（§8）。前の段階の取り込み後に次へ。
- **C++ は変えない**（`native/` は全段階で対象外）。判定は GDScript だけで行う。
- **イベントエディターのファイルには触れない**（Codex が作業中）：`scripts/strategy/scenario_event_editor.gd`・`scenario_event.gd`・`scenario_event_view.gd`・`cutscene_editor.gd`、外枠の `strategy_map_editor.gd`。ただし勝ち条件の欄は今 `strategy_map_editor.gd` の中にあるため、**段階③b だけは `strategy_map_editor.gd` に触れずには作れない**（§6.2）。③b は Codex の作業が終わり、作者の許可が出てから始める。
- §9 の相談点は作者の返事待ち。返事で変わるのは §9 に書いた値だけで、段階の分け方は変えずに済むようにしてある。

## 用語（初心者向け）
- **刻み（tick）**：戦闘の計算の1歩。既定で1秒＝30刻み（`rules.tick_rate`、`sim.rate()`）。
- **取る側**：take・hold の条件で「そこに居れば勝ちに近づく」側。条件の `winner` と同じ側（§1.3）。
- **占領の進み**：取る側が条件を満たしている刻みの数。秒数×刻みの速さに届いたら成立。
- **物の名前**：地図の物ひとつに付ける名前。今ある「イベントで使う名前」（地図データの `event_name`）をそのまま使う（§3、§9-1）。

## 0. 今の作り（2026-12-11 調査、HEAD ce6a082c）
- `scripts/battle_objectives.gd`：`valid_entry` / `valid` / `clean`。形は `{"kind":"defeat","person":id または "mark":名前,"winner":"attack"|"defend"}`、最大16件。拠点の欄名 `battle_objectives`、戦闘設定の欄名 `objectives`。
- `scripts/battle_sim.gd`：`objectives`（:161）、`_objective_marks`（:162、目印→戦闘設定の部隊の並び）、`setup` で作る（:693-698）。`step()` の終わりで `running and winner == -1` のとき `_check_objectives()`（:1363）。`_check_objectives`（:1052）は**並びの先の成立した条件**で `native.resolve_battle` する。`_objective_met`（:1062）は defeat だけ。
- 区域の判定の前例：`battle_person_in_area`（:1045）は `map.areas[名前]`（`Rect2i`、両端のマスを含む）と `Vector2i(pos[u].floor())` で判定。
- 物：`battle_map.gd` の `objects[]` は読み込み時に `event_name` を持てる（:196-199）。`object_by_event_name(名前)`（:1117）、足元のマス `object_cells(ob)`（:713）がある。名前は地図エディター `scripts/editor/tool_object.gd` の「イベントで使う名前」欄（:702-734、重複は拒否）で付ける。
- 耐久物 `structures.gd`：`list[k] = {"ob","unit","state"}`、`state` は normal/damaged/burning/broken。`unit` は C++ の動かないユニット（陣営 `team` を持つ。占領の数から除く必要がある）。景観物 `scenery.gd`：`list[k] = {"ob","hp","max_hp","pos"}`。
- 地点・区域：`map.points`（名前→`Vector2` マス単位）、`map.areas`（名前→`Rect2i`）。
- 編集：勝ち条件の欄は `strategy_map_editor.gd` の `_battle_objectives_setting` / `_fill_battle_objectives`（:1002-1087）。保存の検査は `scripts/strategy/scenario_authoring.gd`（:384）。戦略戦闘への受け渡しは `strategy_battle.gd`（:101-103、`clean` を通すだけ）。
- 戦略の戦闘の部隊はすべて人材の部隊（`strategy_battle.gd` :55-76）。部隊の `mark` はステージ制の戦闘設定（`data/stage*.json` 等）でだけ使われ、編集画面は無い。
- 途中保存 `CHECKPOINT_VERSION := 5`（:39）。巻き戻し（BATTLE-REWIND）の段階①が同じ `battle_sim.gd` を変える予定。

## 1. データの形（JSON）

### 1.1 新しい kind
`kind` を省略した条件は無い（第1段と同じく必須）。**`battle_objectives` 欄そのものを省略したときは今と同じ**（全滅・時間切れだけ）。既存の defeat の書き方は一切変えない。

| kind | 意味 | 必須の欄 | 省略できる欄（既定） |
|---|---|---|---|
| `defeat` | 倒す（第1段のまま） | `person` か `mark` のどちらか1つ、`winner` | なし |
| `destroy` | 物を壊す | `object`（物の名前）、`winner` | なし |
| `take` | 物・地点を取る（取る側が触れる／一定時間そばに居る） | `object` か `point` のどちらか1つ、`winner` | `seconds`（0＝触れた瞬間）、`range`（1） |
| `hold` | 区域を一定時間占領する | `area`、`seconds`、`winner` | なし |

```json
"battle_objectives": [
  {"kind": "defeat",  "person": "hero_01", "winner": "defend"},
  {"kind": "destroy", "object": "北の門", "winner": "attack"},
  {"kind": "take",    "object": "宝箱", "winner": "attack"},
  {"kind": "take",    "point": "祭壇", "seconds": 5, "range": 1, "winner": "attack"},
  {"kind": "hold",    "area": "本丸", "seconds": 30, "winner": "attack"},
  {"kind": "hold",    "area": "橋", "seconds": 60, "winner": "defend"}
]
```
- 最後の例は「守り側が橋を60秒守り切ったら守り側の勝ち」。負け条件は第1段と同じく「相手側の勝ち」として書く。

### 1.2 値の範囲（`valid_entry` で検査）
- `object` / `point` / `area` / `person` / `mark`：空白だけでない文字列。kind ごとに上の表の欄**以外の対象の欄があれば無効**（例：take に `object` と `point` の両方、destroy に `area`）。
- `seconds`：整数（`floorf(v) == v`）。take は 0〜3600、hold は 1〜3600。
- `range`：整数 0〜8（マス）。take だけに書ける。
- `winner`：`attack` / `defend`。件数は今と同じ最大16。
- 知らない kind は無効（保存の検査で止まる。戦闘では `clean` で捨てる＝今と同じ）。

### 1.3 「取る側」＝ `winner`
take・hold は「`winner` 側がそこを取ったら `winner` 側の勝ち」。取る側と勝つ側を別に書く欄は作らない（「攻め側が取ったら守り側の勝ち」は意味がないため）。攻め側の陣営番号は `_attack_team`、守り側は `1 - _attack_team`（defeat と同じ）。

## 2. 判定の決まり

### 2.1 destroy（物を壊す）
- 対象：今の地図の `object_by_event_name(object)`。
  - 耐久物（定義に `hp`、`scenery` でない）：`structures.list` の該当の `state == "broken"` で成立。
  - 景観物（`scenery` で `hp` あり）：`scenery.list` の該当の `hp <= 0` で成立。
  - `hp` の無い物・見つからない物：成立しない（読み込み時に警告、§3.3）。
- 誰が壊しても成立する（味方が壊しても、ギミックが壊しても）。

### 2.2 take（物・地点を取る）
- 「そば」の範囲：
  - 地点：地点のマス `Vector2i(points[名前].floor())` から、縦横斜めの距離（チェビシェフ距離＝縦の差と横の差の大きい方）が `range` 以下のマス。
  - 物：`map.object_cells(ob)` のどれかのマスから `range` 以下のマス。
- ユニットのマスは `Vector2i(pos[u].floor())`（`battle_person_in_area` と同じ）。
- 進み方は hold と同じ（§2.4）。`seconds == 0` なら、取る側が1体でもそばに居て相手が居ない刻みで即成立。

### 2.3 hold（区域を占領する）
- 範囲は `map.areas[area]`（`Rect2i.has_point`）。

### 2.4 占領の数え方（take・hold 共通。値は §9-2・§9-3 で相談）
- **数えるユニット**：生きている（`alive[u] != 0`）、陣営 0 か 1、**耐久物のユニット（`structures.list[].unit`）ではない**。隊長・兵・召喚された部隊を区別しない（おすすめ。§9-3）。
- 1刻みごとに、範囲の中の「取る側の数」と「相手側の数」を数える：

| 中にいる | 進み |
|---|---|
| 取る側だけ | 1刻み進む |
| 両方 | 止まる（増えも減りもしない） |
| 相手側だけ・誰もいない（取る側が0） | 0 に戻る |

- `進み >= seconds × rate()`（`seconds == 0` は「取る側だけ」の刻みが1回あれば成立）で成立。
- 進みは条件ごとに1つ（`_objective_progress: PackedInt32Array`、条件の並びと同じ長さ）。defeat・destroy の欄は使わない（0のまま）。
- 地図の切り替え（`switch_map`）では、名前の引き直しをして進みを 0 に戻す。新しい地図に無い名前の条件は成立しない（警告は出さない。切り替え先に無いのは作者の意図でありうるため）。
- 重さ：1刻みに**ユニットを1回だけ**なめ、各ユニットのマスを take・hold の条件の範囲（前もって `Rect2i` に直しておく。物の take は足元マスの外接四角を `range` だけ広げたものと、マスの集合で判定）と照らす。take・hold が1件も無い戦闘では何もしない。段階①の PR で、ユニット2000体・hold 16件の1刻みの時間を測り、PR に書く（目安 1ms 未満。超えたら architect に相談）。

### 2.5 決着のしかた（同時達成・相打ち）
- 判定の場所は今と同じ（`step()` の最後、`running and winner == -1` のとき）。全滅・台本の勝敗（`_scripted_winner`）・時間切れが同じ刻みに起きたら、**それらが先**（今と同じ。C++ の勝敗が先に決まっているので勝ち条件は見ない）。
- 同じ刻みに複数の勝ち条件が成立したとき：
  - 成立したものの `winner` がすべて同じ → その側の勝ち。
  - 攻め側の勝ちと守り側の勝ちが混ざる → **守り側の勝ち**（作者の決定「相打ちは守り側の勝ち」）。
  - 第1段の「並びの先のもの」はこれで置き換わる。勝つ側が同じなら結果は変わらないので、第1段の試験（`tests/check_battle_objectives.gd`）はそのまま通ること。
- 決着は今と同じく `native.resolve_battle(陣営)` → `_pull()`。

### 2.6 途中保存・巻き戻し
- 途中保存（`capture_checkpoint` / `restore_checkpoint`）に `_objective_progress` を足し、`CHECKPOINT_VERSION` を1つ上げる（その時点の値＋1。BATTLE-REWIND ①で上がっていればその次）。古い版の読み込みは今の規則のまま。復元時に長さが条件の数と違えば失敗にする。
- 巻き戻し（BATTLE-REWIND）では**一緒に戻す**（位置が戻るのに進みだけ残ると食い違うため）。BATTLE-REWIND §3.2 の表に1行足す扱い。
- このため段階①は **BATTLE-REWIND ①の取り込み後**に始める（同じ `battle_sim.gd` を変えるため。§8）。

## 3. 目印・名前の付け方と警告

### 3.1 物に名前を付ける（おすすめ：既存の「イベントで使う名前」を使う。§9-1）
- 地図データの `objects[].event_name` をそのまま勝ち条件の `object` に使う。地図の保存形式（vahren-map 版1）は変わらない。名前の重複は今の欄が既に拒否している。
- 地図エディター `tool_object.gd` の欄の見出しを「名前（イベント・勝ち条件で使う）」に、空欄の例を「例：北の門（空欄でも可）」に変えるだけ（段階③a）。

### 3.2 部隊に目印を付ける（おすすめ：今は画面を作らない。§9-4）
- 戦略の戦闘の部隊はすべて人材の部隊なので、`person`（人材ID）で指せる。部隊の `mark` はステージ制の戦闘設定で JSON に書く（今のまま）。
- 部隊に目印を付ける画面は、ステージ制の編成エディターを作るときに一緒に作る（今回は作らない）。

### 3.3 存在しない名前の警告（戦闘の読み込み時に1回）
- `battle_sim.gd` の `setup` の最後（地図と部隊がそろった後）で、条件ごとに1回だけ調べる：

| 条件 | 警告する場合 |
|---|---|
| defeat の `mark` | 戦闘設定の部隊のどれにも無い |
| destroy の `object` | 地図に無い、または `hp` の無い物 |
| take の `object` / `point` | 地図に無い |
| hold の `area` | 地図に無い |
| defeat の `person` | **警告しない**（戦略では、その人材がこの戦闘に出ていないのは普通のため。存在しない人材IDは編集時に出す §3.4） |

- 文の形：`勝ち条件 %d 番目：地図に物「%s」がありません（この条件は成立しません）` のように、番号・種類・名前を入れる。`push_warning` に加え、試験で数えられるよう `objective_warnings: PackedStringArray` に同じ文を残す（表示には使わない）。
- 同じ戦闘の中で同じ文を二度出さない（`switch_map` 後には出さない。§2.4）。

### 3.4 編集時の警告（段階③b）
- 勝ち条件の欄で、拠点の戦闘地図（`battle_map`）を読み、物の名前・地点・区域の候補を選べるようにする。今の値が候補に無いときは「（○○：地図にありません）」の項目を足して選んだ状態にする（今の人材の欄の「登録されていません」と同じやり方）。
- 人材IDが作品に無いときも同じ表示（今のまま）。
- 保存は止めない（地図を後で直す作り方を妨げないため）。保存を止めるのは §1.2 の形の誤りだけ（`scenario_authoring.gd` の今の検査）。

## 4. 画面の表示（最小限。段階②）
- `main.gd` の `_update_hud` に、**進みが 0 より大きい take・hold の条件だけ**1行ずつ足す：`「本丸」占領中 12/30秒（攻め側）`、take は `「祭壇」確保中 3/5秒（攻め側）`。秒は切り捨て。`seconds == 0` の take は出さない（一瞬で決まるため）。
- `battle_sim.gd` に読み取り用の関数を1つ足す（段階①で作る）：
```gdscript
# 進みのある take・hold の条件の一覧。表示用。
# 戻り値：[{"index": int, "kind": String, "name": String, "winner": String, "ticks": int, "need_ticks": int}]
func objective_progress_rows() -> Array[Dictionary]
```
- 地図上の区域の枠・色付けは今回作らない（将来の候補）。
- 決着の文（「青の勝ち」等）は今のまま。どの条件で決まったかは `sim.objective_result: Dictionary`（`{"index": int, "kind": String}`、条件以外で決まったら空）に残す（段階①）。表示は今回しない。

## 5. 編集UIの最小案（段階③）

### 5.1 ③a 物の名前の欄（`tool_object.gd`、Codex と競合しない）
- §3.1 の見出しと例の文だけ変える。動きは変えない。

### 5.2 ③b 勝ち条件の欄（新しいファイル＋ `strategy_map_editor.gd` の差し替え）
- 新しいファイル `scripts/strategy/battle_objectives_form.gd`（`class_name` なし、`RefCounted` か `VBoxContainer` を継ぐ部品）に、今の `_fill_battle_objectives` の中身を移して広げる。`strategy_map_editor.gd` 側は、`_battle_objectives_setting` / `_fill_battle_objectives`（:1002-1087）を「部品を作って `_inspector` に入れ、変更時に `mark_dirty()` を呼ぶ」数行に置き換えるだけ。**これ以外の行は変えない**。
- 1行（1条件）の部品（左から）：
  1. 種類 `OptionButton`：「人材を倒す」「目印の部隊を倒す」「物を壊す」「物を取る」「地点を取る」「区域を占領する」。
  2. 対象：人材は今の人材一覧、目印は今の `LineEdit`、物・地点・区域は地図の名前の一覧（`OptionButton`、§3.4 の「地図にありません」項目つき）。地図が読めないときは `LineEdit` にする。
  3. 秒数 `SpinBox`（take・hold のときだけ。take 0〜3600、hold 1〜3600、既定 take 0・hold 30）。範囲 `SpinBox`（take のときだけ、0〜8、既定1）。
  4. 勝つ側 `OptionButton`：倒す・壊すは「〜したら攻め側の勝ち／守り側の勝ち」、取る・占領は「攻め側が取ったら攻め側の勝ち／守り側が守り切ったら守り側の勝ち」。
  5. 削除ボタン。最後に「＋ 勝ち条件を足す」（最大16で押せない。今と同じ）。
- 種類を変えたら、その種類に要らない欄を消し、要る欄に既定値を入れる（§1.2 を常に満たす）。
- 今の `_repair_previous` が空でないときに押せなくする扱いは、そのまま引き継ぐ。
- **③b ができるまでの注意**：今の欄は destroy・take・hold を「目印の部隊を倒す」と表示してしまう。③b までは新しい種類は JSON に手で書き、エディターの勝ち条件の欄はさわらないよう、段階①の PR 本文と作者向けの説明に書く。

## 6. 触るファイル（段階ごと）
- 共通の禁止：`native/` 全部、`SConstruct`、イベントエディター4ファイル、`scripts/event_runner.gd`、既存の合格試験の期待値。`strategy_map_editor.gd` は ③b だけ、§5.2 の範囲だけ。
- ①：`scripts/battle_objectives.gd`、`scripts/battle_sim.gd`（勝ち条件の判定・進み・警告・途中保存・巻き戻しへの登録・`objective_progress_rows`・`objective_result`）、`scripts/strategy/scenario_authoring.gd`（:385 の文を「種類ごとに必要な欄」を言う文に変える1か所だけ）、`tests/check_battle_objectives_2.gd`（新規）、`tests/bench_battle_objectives.gd`（新規）、試験用の小さな地図・戦闘設定（`tests/` の下に新規。既存の data は変えない）。
- ②：`scripts/main.gd`（`_update_hud` の数行だけ）、`tests/render_battle_objectives.gd`（新規）。
- ③a：`scripts/editor/tool_object.gd`（見出し・例の文だけ）、その試験（既存の物の名前の試験があればそこへ足す。無ければ `tests/check_object_name_field.gd` 新規）。
- ③b：`scripts/strategy/battle_objectives_form.gd`（新規）、`scripts/strategy/strategy_map_editor.gd`（§5.2 の差し替えだけ）、`tests/check_battle_objectives_form.gd`（新規）。

## 7. 合格試験

### ①（`tests/check_battle_objectives_2.gd`、headless）
1. 形：§1.1 の例6件が `valid`。無効の例がすべて `valid_entry == false`：destroy に `object` 無し、take に `object` と `point` の両方、take に `point` も `object` も無し、hold に `seconds` 無し、hold の `seconds` 0、`seconds` 1.5、take の `range` 9、destroy に `area`、kind が `capture`。
2. 省略時：`objectives` の無い戦闘設定で、勝ち条件を入れる前と同じ勝者・同じ刻みで終わる（同じ種で2回比べる）。
3. destroy（耐久物）：名前「門」を付けた城門を攻撃側に壊させ、`state` が broken になった刻みで攻め側の勝ち。`objective_result.kind == "destroy"`。
4. destroy（景観物）：名前を付けた木の `hp` が0になった刻みで成立。
5. take（地点、`seconds` 0）：攻め側の1部隊だけを地点へ動かし、`range` 内に入った刻みで攻め側の勝ち。`range` の1つ外では成立しない。
6. hold：攻め側だけが区域に居続けると、入ってから `seconds × rate()` 刻みで成立（±1刻み）。途中で守り側が入ると進みが止まる（`objective_progress_rows` の `ticks` が変わらない）。攻め側が全員出ると 0 に戻る。
7. 数えないもの：区域の中に攻め側の耐久物（陣営つきの物）だけがある場合、進みは 0 のまま。
8. 同時達成：同じ刻みに「攻め側の勝ち」の条件と「守り側の勝ち」の条件が成立 → 守り側の勝ち。両方「攻め側の勝ち」→ 攻め側の勝ち。
9. 警告：地図に無い物・地点・区域、部隊に無い目印、`hp` の無い物の destroy で、`objective_warnings` がそれぞれ1件ずつ（同じ戦闘で増えない）。人材IDの欠場では0件。
10. 途中保存：hold の途中で `capture_checkpoint` → `restore_checkpoint` した後、進みが同じ。条件の数が違う記録は復元に失敗し、今の状態が変わらない。
11. 巻き戻し：hold の途中で数秒戻すと、進みも戻る（BATTLE-REWIND ①の API を使う）。
12. 地図の切り替え：切り替え後は進みが 0、新しい地図に無い名前の条件は成立しない。

### ①の計測（`tests/bench_battle_objectives.gd`、headless）
- ユニット約2000体・hold 16件で、勝ち条件の判定にかかる1刻みあたりの時間を表示（合否ではなく PR に数字を書く）。

### ②（`tests/render_battle_objectives.gd`、描画あり）
- hold の途中で HUD に `「本丸」占領中 n/30秒（攻め側）` の行が出る。進み0の条件の行は出ない。画面の写しを `/tmp` に保存して PR に貼る。

### ③a・③b（エディターの試験。**入力はすべて `root.push_input` の本物の入力**。関数を直接呼んで値を入れない）
- ③a：地図エディターで物をマウスのクリックで選び、名前の欄をクリック→文字キーで「北の門」→Enter。物の `event_name` が「北の門」になり、見出しが「名前（イベント・勝ち条件で使う）」。
- ③b（`tests/check_battle_objectives_form.gd`）：
  1. 戦略エディターで拠点をクリックで選び、「＋ 勝ち条件を足す」をクリック → 種類の `OptionButton` をクリックし、出た一覧を下矢印キーと Enter で「区域を占領する」にする → 区域の一覧から「本丸」を選ぶ → 秒数の欄に「45」を打って Enter → 保存。拠点の `battle_objectives` が `[{"kind":"hold","area":"本丸","seconds":45,"winner":"attack"}]`。
  2. 種類を「物を取る」に変えると、`area` が消え `object`・`range` が入り、`valid` を満たす。
  3. 地図に無い区域名の条件を読み込むと「（○○：地図にありません）」が選ばれた状態で表示され、保存は止まらない。
  4. 既存の defeat の条件（人材・目印）の表示と変更が今と同じ（第1段の編集の試験があればそのまま通る）。

### 全段階の回帰
- `tests/check_battle_objectives.gd`（第1段）がそのまま通る。
- `docs/claude/build-and-test.md` の戦闘・戦略の通常の試験一式。成功／失敗数を PR に書く。

## 8. 段階（1 Issue・1 PR ずつ）

| 段階 | 目的 | 作業ブランチ（例） | 依存 | 担当の目安 |
|---|---|---|---|---|
| ① 判定 | destroy・take・hold、同時達成は守り側、警告、途中保存・巻き戻し、表示用の読み取り関数 | `claude/project-thread-3c1jb4`（段階ごとに作り直す） | #1349（済）、**BATTLE-REWIND ①の取り込み後**（同じ `battle_sim.gd`） | implementer（数え方と途中保存の版は architect が確認） |
| ② 表示 | HUD に占領の進み | `claude/project-thread-3c1jb4`（段階ごとに作り直す） | ①、**BATTLE-REWIND ③の取り込み後**（同じ `main.gd`） | lightweight-worker（試験は test-runner） |
| ③a 物の名前の欄 | 見出しと例の文 | `claude/project-thread-3c1jb4`（段階ごとに作り直す） | なし（①と並べてよい：ファイルが分かれている） | lightweight-worker |
| ③b 勝ち条件の欄 | 新しい部品、`strategy_map_editor.gd` の差し替え | `claude/project-thread-3c1jb4`（段階ごとに作り直す） | ①、**Codex のイベントエディター作業の終了と作者の許可** | implementer |

- 各段階の Issue 番号は作成時に #228 と #1357 に記録する。各 PR は reviewer の独立レビューの後、作者または指名された取り込み担当が取り込む。

## 9. 決めた点（2026-12-12、作者が就寝前に任せたためおすすめで決定。起きてから見直せる。図 battle-objectives-2.png）

1. **物の名前**：既存の「イベントで使う名前」をそのまま勝ち条件にも使う（**おすすめ**：新しい欄が要らず、地図の保存形式も変わらない。ギミックと勝ち条件で同じ名前を呼べる）／勝ち条件専用の「目印」欄を物に新しく足す（名前の役目は分かれるが、同じ物に2つ名前ができて迷いやすい）。
2. **占領の途中で取る側が居なくなったら**：0に戻る（**おすすめ**：分かりやすい。「30秒居続ける」が文字どおりになる）／そのまま残る（何度も出入りして少しずつ貯められる）／少しずつ減る（中間。決める数値が1つ増える）。
3. **両方が中に居るとき・数える兵**：止まる＋隊長・兵・召喚を全員数える（**おすすめ**：敵を1体でも入れれば邪魔できる。耐久物と「どちらでもない」陣営は数えない）／数の多い方が進む／隊長だけを数える（兵だけ送り込んでも取れない）。
4. **部隊に目印を付ける画面**：今は作らない。戦略は人材IDで足り、ステージ制の編成エディターを作るときに一緒に作る（**おすすめ**：今は付ける場所＝ステージ制の編成画面がまだ無い）／今、拠点の守備の設定に「目印」欄を足す（戦略の部隊は人材なので使い道が少ない）。
5. **勝ち条件の欄（③b）の時期**：`strategy_map_editor.gd` に触れる必要があるので、Codex のイベントエディター作業が終わってから行う（**おすすめ**：同じファイルの同時変更を避ける。それまで新しい種類は JSON に手で書く）／先に `strategy_map_editor.gd` の該当の数十行だけ変えてよいと許可する（早く使えるが Codex の作業と食い違う恐れ）。
