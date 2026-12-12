# BATTLE-REWIND：戦闘の巻き戻し（時間を戻す技）

> **2026-12-12 作り直し（#1447）**：作者の意図「巻き戻しの技は発動時にクイックセーブを行い、その人物が倒れた時に一度だけ時間を戻してクイックセーブ時に戻すという技です。常にセーブをし続ける必要は多分ないです」に合わせ、**1秒ごとの記録（リングバッファ）と `battle_rewind(seconds)` をやめた**。今の形は §2（保存のしかた）・§4（呼び出し口）・§6（合格試験）。時計を2つに分ける（§3.1）・戻すもの戻さないもの（§3.2）・時間制限（§3.3）・区切りの理由（§3.4）は #1427 のまま使う。§0・§1 と §7 の段階①〜③は #1427 当時の記録。

- 元の要望：#1357 の順番3「巻き戻しの土台（既存の `battle_checkpoint.cpp` を使う）」。作者の言葉：「途中セーブ（クイックセーブ）は最後。ただし時間巻き戻しキャラ（技で戦場の時間を数秒戻すようなキャラ）用に、状態の記録・復元の仕組みは欲しい」。
- 設計の分かれ道は、作者が「おすすめで決めて理由を Issue に残す」と任せたため、§9 のとおりおすすめで決定（2026-12-11）。作者は後で見直せる。見直しで変わるのは §9 の項目だけで、段階の分け方は変えずに済むようにしてある。
- 起点：`prototypes-02-09`。段階ごとに 1 Issue・1 PR（§7）。前の段階の取り込み後に次へ。
- **C++ は変えない**（`native/` は全段階で対象外）。Linux .so・Windows .dll の作り直しは不要。
- **イベントエディターのファイルには絶対に触れない**（Codex が作業中）：`scripts/strategy/scenario_event_editor.gd`・`scenario_event.gd`・`scenario_event_view.gd`・`cutscene_editor.gd`、外枠の `strategy_map_editor.gd` も触らない。`scripts/event_runner.gd` も今回は変えない。

## 用語（初心者向け）
- **刻み（tick）**：戦闘の計算の1歩。既定で1秒＝30刻み（`rules.tick_rate`）。
- **保存（巻き戻しの保存）**：技を使った時の戦場全体の写し。メモリの中だけに持ち、ファイルには書かない。
- **使い手**：`rewind_save()` を呼んだ技を使った人（Lua の `hit_attacker()`）。保存は使い手に結びつく。
- **スナップショット**：ある瞬間の戦闘の計算の状態を丸ごと写したもの（バイト列）。
- **区切り**：これより前へは戻れない、という線。地図の作り替えなど、戻すと食い違う出来事が起きたら引く。

## 0. 今の作り（2026-12-11 調査、HEAD 261e0f31）
- C++ `Battle::capture_checkpoint()` / `restore_checkpoint()`（`native/core/battle_checkpoint.cpp`、`VERSION = 29`）。地図（高さ・通行・地形の効果）・兵種の登録・ユニット・部隊・飛び道具・設置技・乱数・刻み・時間制限 `deadline_override` まで全部を書く。復元は「候補に読み込み→検査→兵種と地図の登録が今と同じか照合→入れ替え」で、失敗したら今の状態は変わらない。
  - `scripted_casts`（Lua からの発動の予約）が残っている刻みでは空のバイト列を返す（保存できない）。
  - GDExtension：`BattleNative.capture_checkpoint() -> PackedByteArray`、`restore_checkpoint(PackedByteArray) -> bool`。
- 実測（Linux、`g++ -O2`、平地・1種類の兵・60刻み進めた後。`/tmp` の使い捨て計測で、リポジトリには入れていない）：

  | 地図 | ユニット数 | 大きさ | 記録1回 | 復元1回 |
  |---|---|---|---|---|
  | 64×64 | 200 | 約100KB | 0.26ms | 0.95ms |
  | 128×128 | 400 | 約330KB | 0.77ms | 3.7ms |
  | 256×256 | 1280 | 約1.27MB | 2.9ms | 15.8ms |

  大きさの大半は地図のマスの値。1秒に1回の記録なら大きな戦場でも負担は小さい。復元は1回だけなので、大きな戦場で1コマ分（約16ms）止まる程度。
- GDScript の途中保存（`scripts/battle_sim.gd` の `prepare_checkpoint` / `capture_checkpoint` / `restore_checkpoint` / `_restore_checkpoint_state` / `_finish_checkpoint_restore`、`CHECKPOINT_VERSION := 5`）。C++ のバイト列に加え、GDScript だけが持つ状態を一緒に書く：地図の高さ・地形・覆い、物の状態、ギミックの進み（`started`・`pending`・`slides`・`floods`・`object_changes`）、イベントの一回きりの印 `stage_events._fired`・`_scheduled`、城攻めの CPU の計画 `siege.plans`、耐久物 `structures.checkpoint_state()`、景観 `scenery.checkpoint_state()`、予備隊の到着、台本の待機・操作権、覚醒 `_lasting_awakenings`、戦闘の合図 `_battle_signals`、経験値 `growth.checkpoint_state()`。全体を SHA-256 で照合する。**ファイルへの保存用で、毎秒呼ぶには重い**（地図の文字列化・照合値の計算がある）。
- GDScript の `tick` は `_pull()` で `native.get_tick()` を写したもの。イベント（`stage_events.step(tick + 1)`）、ギミック（`gimmicks.step(tick + 1)`）、会話（`main.gd` の `gimmick_view.begin_due_dialogue(sim.tick)`）、表示の光（`battle_view.gd` の `flash.expires <= view.sim.tick`）、経験値の倍率の時計（`growth.set_clock(tick, dt)`）がこの値を使う。
- 時間制限は C++ 側（`get_deadline_ticks()`、`change_deadline(seconds)`：今の締め切りに秒を足す。範囲 ±3600、`tick + 1` 未満にはならない）。
- Lua：
  - 命中時の Lua `on_hit_lua`（`scripts/skill_hit_lua.gd`）と補助の技の「かけたときの Lua」（`_apply_buff_lua`）：**C++ の刻みが終わった後**に GDScript が実行する。結果は「要求の一覧」（`exp_requests`・`status_requests`）で返し、GDScript が後から適用する。
  - 発動条件の Lua `cast_lua`（`skill_cast_lua.gd`）・状態の周期 Lua・対象を選ぶ Lua `pick_lua`：**C++ の刻みの途中**で Callable から呼ばれる。
  - ギミックの開始条件 Lua（`CheckpointTrigger`）：条件の判定だけ。
- ユニットは倒れても配列から消えない（`alive` が 0 になるだけ）。ユニット数・部隊数は戦闘中に増えるだけ（召喚・予備隊の到着・耐久物の登録）。表示側（`battle_hit_log.gd`・`battle_skill_particles.gd` の `_known_units`）も「増えるだけ」を前提にしている。

## 1. 何を巻き戻すか（おすすめ：戦場全体を n 秒前へ）

| 案 | 中身 | 良い点 | 困る点 |
|---|---|---|---|
| **A 戦場全体を n 秒前へ（おすすめ）** | C++ の計算の状態を丸ごと n 秒前のスナップショットへ戻す | 既存の `restore_checkpoint` をそのまま使える。食い違いが起きない（全員・弾・設置技・乱数が同じ瞬間にそろう） | 味方の有利な出来事も戻る（それが「時間を戻す」なので自然） |
| B 特定の部隊だけ | 選んだ部隊の位置・体力・状態だけ戻す | 「味方だけ戻す」技が作れる | C++ に部分的な書き戻しの新しい関数が要る。弾・設置技・相手の狙いとの食い違いの扱いが重い |
| C 特定ユニットの体力・位置だけ | 1体の体力と位置だけ数秒前の値にする | 軽い | 巻き戻しというより「回復＋瞬間移動」。既存の回復・移動の技で近いことができる |

- **決定：A**。B・C は A の記録（同じリングバッファ）から値を読むだけで後から作れるので、将来の段階候補に回す（§8）。

## 2. 保存のしかた（#1447）

### 2.0 やめたもの：1秒ごとの記録（#1427 段階①）
- #1427 では、巻き戻しの技がある戦闘で1秒ごとに写し、10秒分をリングバッファに持って `battle_rewind(seconds)` で n 秒前へ戻していた。作者の意図（技を使った時に保存し、倒れたら1回だけ戻る）と違うので #1447 でやめた。`interval_sec`・`keep_sec`・`max_per_battle`・`cooldown_sec`・`always_record`、`want_record`・`push`・`pick`・`drop_after`・`available_seconds`、`request_rewind`・`rewind_available_seconds`・`rewind_left` は消した。

### 2.1 保存の係（`scripts/battle_rewind.gd`、`class_name` なし・`RefCounted`）
1件の保存（`Dictionary`。同じ刻みに保存した人どうしは同じ1件を共有する）：
```gdscript
{
	"native_tick": int,          # C++ の刻み（native.get_tick()）
	"story_tick": int,           # 物語の時計（§3.1）
	"core": PackedByteArray,     # native.capture_checkpoint()
	"growth": Dictionary,        # growth.checkpoint_state()（growth が無い戦闘は {}）
	"siege_plans": Variant,      # siege.plans.duplicate(true)
	"structures": Array,         # 耐久物の状態の名前だけ（§3.2）
	"units": int, "squads": int, # 保存時のユニット数・部隊数（照合用）
	"bytes": int,                # core.size()（メモリ計算用）
	"objective_progress": PackedInt32Array,  # 勝ち条件の占領の進み（BATTLE-OBJECTIVES-2 §2.6）
}
```
持つ値と関数：
```gdscript
const RESAVE_AFTER_CUT := true   # 区切りの決まり（§2.4）。決まりはここと cut() の1か所だけ
var saves := {}       # 使い手のユニット番号 → 保存（1人につき1つ。新しく保存すれば上書き）
var pending := {}     # 使い手 → true：この刻みの最後に写す（技の要求・区切りの取り直し）
var used := {}        # 使い手 → true：この戦闘で戻った人（1人1回）
var rewinds := 0      # この戦闘で戻った回数（途中保存の版6の rewind_used）
var last_cut := ""    # 最後の区切りの理由（同じ刻みは「、」でつなぐ）
func setup(rules: Dictionary) -> void
func can_save(holder: int) -> bool          # まだ戻っていない・上限で止まっていない
func has_save(holder: int) -> bool          # 保存を持っている（この刻みに写す予定も含む）
func request(holder: int) -> void           # この刻みの最後に写す
func store(holders: Array, snapshot: Dictionary) -> void   # 写した1件を待っていた全員に結びつける（メモリの上限を見る）
func total_bytes() -> int                   # 共有の1件は1回だけ数える
static func oldest(saves: Dictionary, fallen: Array) -> int # 倒れた人のうち、いちばん古い保存の人（同じ刻みは番号の小さい人）
func consume(holder: int, native_tick: int) -> void        # 使い切り・1人1回の印・戻った時より後の保存と要求を消す
func drop(holder: int) -> void
func cut(reason: String) -> void            # §2.4
func clear(reason: String) -> void          # 途中保存の読み込み：全部消す（取り直さない）
func end_step() -> void
```

### 2.2 rules の `battle_rewind`（作品の `rules.json`。省略可）
```json
"battle_rewind": {"memory_mb": 64}
```
- `memory_mb`：持っている保存の合計の上限（整数 8〜512、既定 64）。1件だけで超えるならその戦闘では保存をやめ、`push_warning` を1回だけ。合計が超える新しい保存はしない（前の保存のまま。警告は1回だけ）。
- 使わなくなった欄（`interval_sec`・`keep_sec`・`max_per_battle`・`cooldown_sec`・`always_record`）が書いてあれば、1つずつ `push_warning` して無視する。1戦闘の回数は「1人1回」で決まっていて、rules では変えない。
- 範囲外・型違いの値は既定値にして `push_warning`。

### 2.3 保存する・戻す規則
- **保存の係を作るのは巻き戻しの技がある戦闘だけ**：出撃時に、読み込んだ `on_hit_lua`（補助の技のかけたときの Lua を含む）の本文に `rewind_save(` があるとき。それ以外の戦闘では係を作らず、`capture_checkpoint` を一度も呼ばない（rules に `battle_rewind` があっても同じ）。係があっても、保存の要求が無いうちは写さない。
- **保存**：Lua の `rewind_save()` が受け付けたら、その刻みの最後に1回だけ写す（その刻みに何人分・何回要求があっても1回。写した1件を全員で共有）。`capture_checkpoint()` が空（Lua 発動の予約が残る）なら要求を残して次の刻みで試す。写す前に使い手が倒れたら保存しない。
- **保存できる人**：生きている・この戦闘でまだ戻っていない・勝敗が決まっていない・保存の上限で止まっていない。新しく保存すれば前の保存を上書きする。
- **戻す**：刻みの最後に、保存を持つ使い手のうち倒れた（`alive == 0` かつ体力 0）人がいれば、いちばん古い保存の人の保存へ1回だけ戻す。戻ったらその人の保存は使い切りで、`used` に入る（もう保存できない＝1人1回）。
- **何人もいるとき**：戻った時より後に取ったほかの人の保存は消える（その未来は無くなったので）。戻った時以前の保存は残る。同じ刻みに2人以上倒れたら、いちばん古い保存へ1回だけ戻り、その人の保存を使い切る（同じ刻みの保存を共有していた人は、戻った先で生きているので保存も残る）。
- **戻らない場合**：撤退した（体力が残ったまま戦場を出た）使い手、勝敗が決まった刻み、区切りと同じ刻みに倒れた使い手（§2.4）。戻らなかった倒れた人の保存は捨てる。
- 刻みの最後の順番（`_rewind_end_of_step`）：勝敗が決まっていたら要求を捨てて終わり → ユニット・部隊が増えたかの区切り（§3.4-3）→ 倒れた使い手の巻き戻し（戻ったらこの刻みの保存の要求は捨てて終わり）→ 保存（技の要求・区切りの取り直し）。

### 2.4 区切りの後（作者に相談中。おすすめ案で実装）
- 保存の後に区切り（§3.4 の理由すべて）が起きたら、その保存は使えなくなる。**おすすめ案：区切りの刻みの最後に、生きている使い手の保存を自動で取り直す**（`RESAVE_AFTER_CUT := true`）。使い手は区切りより後の状態へ戻ることになる。
- 区切りと同じ刻みに倒れた使い手は、区切りより前の保存しか無いので戻らない。
- 別案「区切りで保存が消える」にするときは `RESAVE_AFTER_CUT` を false にするだけ（`cut()` が使い手を取り直しの予定に入れなくなる）。

## 3. GDScript 側の状態の扱い

### 3.1 時計を2つに分ける（重要）
- C++ の刻みはスナップショットと一緒に戻る。そのままだと、刻みで動いているイベント・ギミック・会話・表示の光・経験値の倍率が「もう一度同じ時刻」を通り、二重に起きたり止まったりする。
- **決定**：`battle_sim.gd` に `var native_tick := 0` と `var _rewound_ticks := 0` を足す。`_pull()` で
  ```gdscript
  native_tick = native.get_tick()
  tick = native_tick + _rewound_ticks
  ```
  とする。**`sim.tick` は「物語の時計」として戻らない**（今までどおり増えるだけ）。巻き戻すたびに `_rewound_ticks += 戻した刻み数`。巻き戻しを一度も使わない戦闘では `tick == native_tick` で、今と全く同じ。
- C++ の刻みと比べる・C++ へ刻みを渡す箇所だけ `native_tick` を使う。**段階①の PR で `battle_sim.gd`・`gimmick_runner.gd`・`siege_ai.gd`・`main.gd`・`battle_view.gd`・`strategy/strategy_battle.gd`・`strategy/active_battle_save.gd`・`bridge.gd` の `tick` の使い方を全部調べ、表（場所／どちらの時計か／理由）を PR の説明に載せる**。設計時に確かめた分は次のとおり（行番号は HEAD 261e0f31）：

  | 場所 | 時計 | 理由・直し方 |
  |---|---|---|
  | `battle_sim.gd` `_restore_checkpoint_state` の `gimmicks.restore_person_orders(…, base_tick)`・`gimmicks.restore_result_signals(…)`（:2735-2736） | **物語** | 中身（`gimmick_runner.gd` :180-184・:644-648）はギミックの開始刻み `entry.start`（物語の時計）と比べる。今は `native.get_tick()` を渡しているが、版6の保存を読むと C++ の刻みだけ戻っていて `start` は戻らないため、台本の指示・結果の合図が二重に出る／出なくなる。**`native.get_tick() + _rewound_ticks` を渡す**（この時点ではまだ `_pull()` 前で `tick` が古いので、`tick` 変数は使わない。`_pull()` は後の `_finish_checkpoint_restore` で呼ばれる）。そのため `_rewound_ticks` は、この2行より**前**に保存データから読み込んで代入しておく（§3.1 の途中保存の項）。巻き戻しを使っていない保存（版5）では `_rewound_ticks == 0` なので今と同じ値 |
  | `battle_sim.gd` `_restore_checkpoint_state` の `base_tick`（`_checkpoint_route[-1][1]`、:2734） | 物語 | 地図の切り替え時の `tick` を記録したもの（:2383）。物語どうしで比べるのでそのまま |
  | `gimmick_runner.gd` `_add_hazard`（:597-609） | **C++ へ渡す分だけ C++** | `_tick_of(start, …)` は物語の時計の `t0`・`t1` を作るが、`native.add_hazard` は C++ の刻みと比べる。巻き戻し後に始まったギミックの当たり判定が `_rewound_ticks` 分ずれる。**`native.add_hazard` には `t0`・`t1` から `sim._rewound_ticks` を引いた複製を渡す**。`sim.scenery.add_hazard` は `scenery.step(tick, …)`（物語）と比べるので、引かない元の値を渡す |
  | `battle_sim.gd` `remaining_seconds()`（:295-296） | **C++** | `time_limit_ticks()`（C++ の締め切り）との差なので `native_tick` を使う |
  | `strategy/strategy_battle.gd` :149 の `sim.tick < sim.time_limit_ticks()` | **C++** | 同上。`native_tick` にする。同じ行の `sim.tick < safety_limit`（無限に回らないための保険）は物語の時計のままでよい（増えるだけなので必ず止まる） |
  | `strategy/active_battle_save.gd` :79 の `sim.tick != int(saved.tick)`、`bridge.gd` :148 の `"tick": sim.tick` | 物語 | 保存時と読み込み後の物語の時計どうしを比べるので、そのまま（読み込みで `_rewound_ticks` が戻るため一致する） |
  | C++ から受け取った刻み（`_evaluate_skill_cast_lua` の `at_tick` など）と比べる箇所 | C++ | C++ の刻みどうし |
  | `stage_events.step(tick + 1)`・`gimmicks.step(tick + 1)`・会話・表示の光・`growth.set_clock` | 物語 | §3.1 冒頭の理由（二重に起きない） |
- 途中保存（ファイル）：`_rewound_ticks` が 0 でないときだけ、`capture_checkpoint()` の payload に `"rewound_ticks": int` と `"rewind_used": int` を入れ、その場合だけ `"version"` を 6 にする（`CHECKPOINT_VERSION := 6`）。0 のときは今と同じ版5の形で書く（C++ の「使うときだけ版を上げる」と同じ考え方）。読み込みで欄が無ければ 0。負の値・型違いは読み込みを拒否（既存の `_checkpoint_error`）。**`rewound_ticks` の読み込みと `_rewound_ticks` への代入は、`_restore_checkpoint_state` の中で `gimmicks.restore_person_orders`・`restore_result_signals` を呼ぶより前、かつ `_pull()` より前に行う**（上の表の1行目）。検査用の候補（`candidate._restore_checkpoint_state`）でも同じ順にする。
- **#1447**：巻き戻しの保存そのものはファイルに入れない（1件が大きな戦場で約1MB あり、途中保存を重くするため）。**途中保存から再開すると巻き戻しの保存は全部消え、取り直さない**（もう一度技で保存するまで戻れない）。`rewind_used` には戻った回数を書く（99 で頭打ち。読み手の検査の範囲のため）。だれが戻ったか（1人1回の印）はファイルに無いので、読み込むと消える。版6・`rewound_ticks` の扱いは #1427 のまま。

### 3.2 一緒に戻すもの・戻さないもの

| 状態 | 扱い | 理由 |
|---|---|---|
| C++ の計算の状態すべて（位置・体力・生死・状態異常・技の待ち時間・飛び道具・設置技・乱数・部隊の命令・CPU の自動の印） | **戻す** | 巻き戻しの本体 |
| 経験値・レベル（`growth.checkpoint_state()`）と C++ の能力の加算 | **戻す** | 戻さないと、倒した敵が生き返ってもう一度倒せば経験値が増える（稼ぎ）。また C++ の加算（版28）は戻るので、レベルだけ残すと能力とレベルが食い違う。両方戻せば食い違わない |
| 城攻め CPU の計画 `siege.plans` | **戻す** | C++ の命令が戻るので、計画だけ新しいと CPU が「もう命令した」と思い込む |
| プレイヤーの「自動で戦う」の切り替え `auto_teams` | **戻さない**。戻した直後に今の値を C++ へ入れ直す | 操作の好みであって戦場の出来事ではない |
| 物語の時計 `sim.tick`、時間制限の残り | **戻さない**（§3.3） | 二重の出来事を防ぐ。時間制限を延ばす抜け道を作らない |
| イベントの一回きりの印 `_fired`・予定 `_scheduled`、会話、戦闘の合図 `_battle_signals`、章の値 | **戻さない** | 会話や演出を二度流さない。物語は「起きたことは起きた」 |
| ギミックの進み（洪水・地すべり・物の変化・待機中の開始条件） | **戻さない** | 地形に効くものは §3.4 の区切りで扱う |
| 景観 `scenery`（燃える・壊れる） | **戻さない** | 環境の出来事。壊れて地形が変わるときは区切り |
| 耐久物 `structures` の地図の差し替え（壊れる・絵の差し替えでマスが変わる） | **戻さない**（区切り） | 通れるマスが変わるため（§3.4-2） |
| 耐久物の状態の名前（`list[k].state` と `ob["state"]`。マスが変わらない「傷んだ」「燃えている」など） | **戻す**（記録の `structures` から） | 体力は C++ と一緒に戻るので、状態の名前だけ残ると食い違う（`structures.step` は `burning` から `damaged` へは戻さないので、放っておいても直らない場合がある）。マスが変わる変化は区切りなので、区切りより後の記録へ戻すときは名前を書き戻すだけで済む。書き戻して値が変わった耐久物は `view_events` に `{"type": "object_state", "index": k, "state": 新しい名前, "map": map}` を足し、絵を直す（`main.gd` の既存の受け取りがそのまま使える） |
| 予備隊の到着・覚醒・台本の待機と操作権 | **戻さない** | 起きたら区切り（§3.4）なので、区切りより後の記録とは食い違わない |
| 表示だけの記録（`events`・`view_events`・`order_log`・`siege.log`） | 戻した刻みで空にする（既存 `_finish_checkpoint_restore` と同じ） | 古い知らせを表示しない |

### 3.3 時間制限
- 時間制限がある戦闘では、戻した後に「残り時間」が戻す前と同じか少し短くなるよう、締め切りを秒単位で補う（`change_deadline(floor((戻す前の残り − 戻した後の残り) / tick_rate))`。秒単位でしか変えられないので、1秒未満はプレイヤーに不利な側へ寄せる）。何回戻しても残りは延びない（#1447 でも同じ）。
- 「時間制限が無い」の判定は `get_deadline_ticks()` の戻り値の意味を段階①で確かめ、無い戦闘では呼ばない（呼ぶと新しく制限ができてしまうため）。確かめた結果を PR に書く。

### 3.4 区切り（ここより前へは戻れない）
次のどれかが起きたら `rewind_cut(理由)` で保存を全部使えなくする（#1447：その刻みの最後に、生きている使い手の保存を取り直す。§2.4）。
1. 地図の切り替え（`switch_map`）。
2. C++ の地形を変える呼び出し（`set_cells`・`set_gate_cells`・`set_layer_cells`、門の開け閉め `gates_closed` の変更、ギミックの地形変化・物の変化、耐久物・景観が壊れてマスが変わったとき＝`structures.step`・`scenery.step` で `broken_cells` が空でないとき）。理由：地形はスナップショットに入っていて戻るのに、GDScript の地図（`map.heights` 等）とギミックの進みは戻らないため。耐久物の状態の名前だけが変わる（マスが変わらない）ときは区切らず、記録から書き戻す（§3.2）。
3. ユニット数・部隊数が増えたとき（召喚・予備隊の到着・耐久物の登録）。`step()` の最後で `native.unit_count()`・`squad_count()` が前の刻みの最後より大きければ区切る。理由：表示側が「ユニットは増えるだけ」を前提にしているため。
4. 覚醒（`transform_unit`）。
5. 台本・ギミックからの部隊への指示。`gimmick_runner.gd` の台本の指示を実行する所（:258-306、その刻みの `_person_orders` を取り出して1件以上実行したとき）で1回区切る。対象は全種類：`person_withdraw`・`person_follow`・`person_release`・`person_hold`・`person_control`・`person_march`・`person_arrival`、台本からの勝敗の決定（`battle_finish`）、時間制限の変更（`deadline_change`）、**台本の技の予約**（`person_skill`・`person_skill_area`・`defeated_skill` → `battle_sim.gd` の `use_person_skill`・`use_person_skill_at`・`use_defeated_skill`（:1086-1143）が C++ の `queue_person_skill` 系で発動の予約 `scripted_casts` を足す）。理由：指示は GDScript 側で消費済み（戻らない）なのに、C++ 側の命令・予約は記録へ戻すと消えるため。
6. **当たり判定のギミック**（`gimmick_runner.gd` の `_add_hazard`、:597-609）。当たり判定は C++ のスナップショットに入る（`battle_checkpoint.cpp` の `hazards`）ので、記録の後に足した当たり判定は戻すと消えるのに、ギミックの開始（`started`）は戻らない。`_add_hazard` の中で `native.add_hazard` を呼んだ後に区切る。記録より前に足した当たり判定は記録に入っているので、戻すとその残りの時間がもう一度効く（戦場の出来事として戻る。区切らない）。
- 段階①の PR では、`battle_sim.gd`・`gimmick_runner.gd`・`structures.gd`・`scenery.gd`・`siege_ai.gd` から C++ の状態を変える呼び出しを全部 grep し、「区切る／区切らない」の表を PR に載せる。区切らないのは「戦闘そのもの」の操作だけ：プレイヤーと CPU の命令、命中時 Lua の状態のかけ外し、経験値によるレベルの加算（どれも一緒に戻るので食い違わない）。
- 区切った理由は `_rewind.last_cut` に残す。戻らなかったとき、デバッグ表示や警告で理由が分かるようにする。
- 途中保存の読み込みは区切りではなく、保存を全部消す（§3.1 の #1447 の項）。

## 4. 呼び出し口（#1447）

### 4.1 battle_sim.gd の関数
```gdscript
func rewind_can_save(unit: int) -> bool      # 保存できるか（§2.3 の「保存できる人」）
func rewind_saved(unit: int) -> bool         # 保存を持っているか（この刻みに写す予定も含む）
func request_rewind_save(unit: int) -> bool  # 保存の要求（この刻みの最後に写す）。受け付けたら true
func rewind_cut(reason: String) -> void      # §3.4 の区切り。保存の係が無い戦闘では何もしない
func _rewind_end_of_step() -> void           # step() の最後に毎回1回（§2.3 の順番）。途中の早期 return でも飛ばさない
func _rewind_capture() -> void               # 待っている使い手の分を1回だけ写す
func _rewind_restore(holder: int) -> int     # holder の保存の時へ戻す。戻した秒数（切り捨て、最低1）。0 は戻れなかった
func _start_rewind() -> void                 # 保存の係を作る（出撃時。試験からも呼ぶ）
```
- `_rewind_restore` の中身は #1427 の `_apply_rewind_request` と同じ：`native.restore_checkpoint(core)`（失敗したら何も変えずに 0 と `push_warning`）→ 経験値 → `siege.plans` → 耐久物の状態の名前（§3.2）→ 占領の進み → `auto_teams` を入れ直す → `_rewound_ticks` を足す → 時間制限の補い（§3.3）→ ユニット・部隊の顔ぶれの取り直しと `_pull()` → `events`・`order_log`・`siege.log` を空に → `view_events.append({"type": "rewind", "seconds": 戻した秒数, "source": 使い手})` と耐久物の `object_state` → `consume`。
- 保存のユニット数・部隊数が今と違ったら（区切りの漏れ）、戻さずに 0 を返し、区切り（理由「保存と部隊の数が合わない」）にして `push_warning`。

### 4.2 Lua の関数（`scripts/skill_hit_lua.gd`）
命中時の Lua と補助の技の「かけたときの Lua」の両方で使える。使い手は `hit_attacker()`（技を使った人・当てた人）。
- `rewind_save()`：使い手の保存を要求する。保存できるとき true（この刻みの最後に写す）、できないとき false（倒れている・もう戻った・勝敗が決まった後・保存の上限で止まった・戦闘につながっていないエディターの下見）。Lua がエラーで止まったら要求は出ない（ほかの要求と同じ「正常に終わったら渡す」）。
- `rewind_saved()`：使い手が保存を持っているか（この刻みの要求も含む）。読むだけ。
- 受け渡し：`evaluate()` の戻り値に `"rewind": {"save": true}`（受け付けたときだけ。無ければ欄なし）。読み取りは既存の `read(...)` に `rewind_can_save`・`rewind_saved` を足す（番号の範囲外は nil＝false）。
- **やめた関数**：`battle_rewind(seconds)`・`battle_rewind_ready()`・`battle_rewind_left()`（作品で使われる前にやめた。呼ぶと「関数が無い」エラー）。
- **呼べない場所**（関数を置かない）：発動条件の Lua（`cast_lua`）、状態の周期 Lua、対象を選ぶ Lua（`pick_lua`）、ギミックの開始条件 Lua、地形の Lua。理由は #1427 と同じ（前の3つは C++ の計算の途中で呼ばれる）。
- 作者向けの一覧（`scripts/strategy/lua_author_reference.gd`）に2つの関数と例を載せる。

### 4.3 技のデータからの使い方（新しい欄は作らない）
「時間を戻すキャラ」は、既存の補助の技＋Lua で作る（試験の作品データと同じ）：
```json
"battle_skills": {
  "time_rewind": {
    "name": "時の巻き戻し",
    "kind": "ally_buff",
    "reach": 1,
    "target": {"base": "self", "shape": "circle", "pick": "nearest", "count": 1},
    "cooldown": 40,
    "on_hit_lua": "if not rewind_saved() then rewind_save() end"
  }
}
```
- 技を使った時に保存し、その人が倒れたら1回だけその時へ戻る。毎回 `rewind_save()` を呼べば「最後に技を使った時」へ戻る技になる。攻撃の技の `on_hit_lua` に書けば「当てた時に保存」になる。
- 発動条件の Lua の `battle_tick()` は C++ の刻み（巻き戻しで戻る）。命中時の Lua の `battle_tick()` は物語の時計（戻らない）。
- ギミックやイベントからの巻き戻しは今回作らない（§8）。

### 4.4 巻き戻した後の見た目（最小限）
- `main.gd` が `view_events` の `"rewind"` を受け取り、`battle_rewind_effect.gd` の `show_rewind()` で、画面全体に薄い青の膜（透明度 0.35 → 0、0.4秒）と、画面上部中央に「**◀◀ 時が戻った**」（1.2秒で消える）を出す。#1447 で文字から秒数を外した（保存の時へ戻るので、戻る長さは場合による）。`show_rewind(seconds)` の引数は `main.gd` との受け渡しの形のために残す。
- ユニット・弾・設置技の絵は C++ の状態を毎コマ読んでいるので、そのまま正しい位置に描かれる。音は今回付けない（§8）。

## 5. 触るファイル（段階ごと）
- 共通の禁止：`native/` 全部、`SConstruct`、イベントエディター4ファイル、`strategy_map_editor.gd`、`scripts/event_runner.gd`、既存の合格試験の期待値。
- ①：`scripts/battle_rewind.gd`（新規）、`scripts/battle_sim.gd`、`scripts/gimmick_runner.gd`（区切りの呼び出しの追加と、`_add_hazard` で C++ へ渡す刻みから `_rewound_ticks` を引く直しだけ。§3.1 の表・§3.4）、`scripts/structures.gd`・`scripts/scenery.gd`（区切りの呼び出しと、耐久物の状態の名前の読み書きの小さな関数だけ）、`scripts/strategy/strategy_battle.gd`（:149 の時間制限との比較を `native_tick` にする1か所だけ）、`scripts/battle_growth.gd`（`restore_checkpoint` が巻き戻しに使えない場合の最小の修正だけ）、`tests/check_battle_rewind.gd`（新規）、`tests/bench_battle_rewind.gd`（新規）。
- ②：`scripts/skill_hit_lua.gd`、`scripts/battle_sim.gd`（要求の受け渡しだけ）、`scripts/strategy/lua_author_reference.gd`、`tests/check_battle_rewind_lua.gd`（新規）、試験用の作品データ（`tests/` の下に置く。既存の作品データは変えない）。
- ③：`scripts/battle_rewind_effect.gd`（新規）、`scripts/main.gd`（生成と `view_events` の受け取りの数行）、`tests/render_battle_rewind.gd`（新規）。
- #1447（作り直し）：`scripts/battle_rewind.gd`・`scripts/battle_sim.gd`・`scripts/skill_hit_lua.gd`・`scripts/battle_rewind_effect.gd`・`scripts/strategy/lua_author_reference.gd`、`tests/check_battle_rewind.gd`・`check_battle_rewind_lua.gd`・`render_battle_rewind.gd`・`bench_battle_rewind.gd`・`editor_lua_author_reference.gd`（一覧の命中時の件数 21 → 20）、`tests/check_battle_objectives_2.gd`（巻き戻しで占領の進みが戻る1項目だけ、新しい呼び方に合わせる）、この仕様書。C++・イベントエディター・`strategy_map_editor.gd`・`event_runner.gd`・`main.gd` は変えない。

## 6. 合格試験（#1447）

### ①（`tests/check_battle_rewind.gd`、headless。小さな戦場で `_start_rewind()` と `request_rewind_save(使い手)` を使う）
1. 保存の要求が無いうちは一度も写さない。要求は刻みの最後に1回だけ写す。
2. 使い手が倒れた刻みに1回だけ戻り、保存の時の位置・体力・C++ の刻みと完全に同じ。倒れた人が生き返る。物語の時計は戻らない。時間制限の残りは戻す前と同じか1秒未満だけ短い。1秒ごとの記録はしない（写したのは保存の1回だけ）。
3. 戻ったら保存は使い切り、もう保存できない。二度目に倒れても戻らない（1人1回）。イベントの印・戦闘の合図は戻らず、二度起きない。
4. 経験値・レベル・C++ の最大体力が保存の時の値に戻る。
5. 何人もいるとき：同じ刻みの保存は1件を共有し、上書きで古い保存は残らない。戻った時より後に取ったほかの人の保存は消え、前に取った保存は残る。
6. 同じ刻みに2人倒れたら（毒の穴の2人）、いちばん古い保存へ1回だけ戻り、その人だけ使い切り、新しい保存は消える。2人とも生き返る。
7. 区切り：地形の変化・当たり判定のギミック・台本の指示（待機・技の予約）・地図の切り替え・ユニット数の増加のそれぞれで、区切りの刻みの最後に保存し直す。区切りと同じ刻みに倒れた使い手は戻らず、保存も残らない。
8. 巻き戻しの技が無い戦闘は（rules に `battle_rewind` があっても）係を作らず、`capture_checkpoint` を呼ばず、`tick == native_tick`。
9. 番号の範囲外・倒れた人・勝敗が決まった後は保存できない。
10. 保存の上限：1件で超えると保存をやめ警告は1回。合計が超える新しい保存はしない。同じ人の上書きは古い分を数えない。
11. rules：既定値、型違い、使わなくなった欄の無視、`memory_mb` を読む。区切りの理由のつなぎ方。
12. 途中保存：巻き戻していない保存は版5（巻き戻しの保存は入らない）。戻った後の保存は版6（`rewound_ticks`・`rewind_used`）。読み込むと時計は保存時と同じで、巻き戻しの保存は消える。台本の指示・結果の合図は予定の物語の時刻に1回だけ。負の `rewound_ticks` は拒否。
13. 壊れた保存へ戻そうとしても 0 で、戦闘の状態は変わらない。
14. 耐久物の状態の名前が保存の値に戻り、通知が出て、次の刻みで食い違わない。
15. 2回続けて（別の人で）戻しても、時間制限の残りは物語の時計で進んだ分だけ減る（延びない）。
- `tests/bench_battle_rewind.gd`：大きな戦場で保存1回・復元1回の時間と1件の大きさを表示する（合否なし）。

### ②（`tests/check_battle_rewind_lua.gd`、headless）
1. 命中時の Lua の `rewind_save()`：当てた人の保存。当たるたびに上書きし、倒れたら最後の保存の時へ戻る。戻った人は二度目に倒れても戻らない。
2. 補助の技のかけたときの Lua：5人にかかって5回呼ばれても、保存は技を使った人の1件・写すのは1回。
3. `rewind_save()` の戻り値と `rewind_saved()`：保存前 false／保存できたら true／その後 true／もう戻った人は false／エディターの下見は false。使わない本文の戻り値には `rewind` の欄が無い。
4. 発動条件・周期・Luaで選ぶでは `rewind_save`・`rewind_saved` が無い（エラー、戦闘は止まらず警告は1回）。やめた `battle_rewind`・`battle_rewind_ready`・`battle_rewind_left` は命中時にも無い。
5. `rewind_save()` の後に Lua がエラーで止まったら保存しない。
6. §4.3 の例の技データで、技を使った時に保存し、倒れたらその時の体力で生き返る。
7. 作者向けの一覧に2つの関数が載り、例を組み立てられる。やめた関数は載っていない。

### ③（`tests/render_battle_rewind.gd`）
1. 実際の戦闘画面で2秒の時点に全員の保存を1回で写し、最初に倒れた人の保存の時（区切りの後は取り直した時）へ戻る。
2. 青い膜（透明度 0.35）と「◀◀ 時が戻った」が出て、0.4秒・1.2秒で消える。入力を受け取らない。消えた弾が残らない。描画ありでは画面の写しが青く寄る。

### 全段階の回帰
- `check_battle_objectives_2`（巻き戻しで占領の進みが戻る）、`check_ally_buff_skill`、`check_skill_hit_lua`、`check_target_select_lua`、`check_growth_lua`、`editor_lua_author_reference`、`check_battle_checkpoint`、`check_strategy`（照合値 `9d4e0516a15f36f1` が変わらない）。

## 7. 段階（1 Issue・1 PR ずつ）

| 段階 | 目的 | 作業ブランチ（例） | 依存 | 担当の目安 |
|---|---|---|---|---|
| ① 記録と復元の土台 | リングバッファ、時計を2つに分ける、区切り、`request_rewind`、途中保存の版6 | `claude/rewind-1-core` | なし | implementer（時計の分け方の表と区切りの表は architect が確認） |
| ② Lua と技 | `battle_rewind` 等の Lua、技データの例、リファレンス | `claude/rewind-2-lua` | ① の取り込み後 | implementer |
| ③ 見た目 | 青い膜と文字、描画の試験 | `claude/rewind-3-view` | ① の取り込み後（② と並べてよい：ファイルが分かれている） | lightweight-worker（試験は test-runner） |

| #1447 作り直し | 技で保存・倒れたら1回戻る（§2・§4・§6） | `claude/project-thread-3c1jb4` | #1427 ①〜③ の取り込み後 | architect |

- 各段階の Issue 番号は作成時に #228 と #1357 に記録する。各 PR は reviewer の独立レビューの後、作者または指名された取り込み担当が取り込む。

## 8. 今回作らないもの（将来の候補）
- 特定の部隊だけ・特定ユニットだけの巻き戻し（§1 の B・C）。同じ保存から値を読めば作れる。
- 勝敗が決まった刻み（使い手が倒れて負けが決まった等）でも戻す仕組み。勝敗の確定で経験値の締めなどが先に動くため、今は戻らない。必要なら作者に相談する。
- 途中保存に巻き戻しの保存と「1人1回」の印を入れること（重いので今回は入れない）。
- 区切りを減らす改良（召喚の後でも戻せるようにする等）。表示側の「増えるだけ」の前提を変える必要があり、範囲が大きい。
- ギミック・イベントからの巻き戻し（イベントエディターの作業が終わってから）。
- 巻き戻しの効果音、巻き戻し中の逆再生の演出。
- クイックセーブ（#1357 の順番どおり最後）。巻き戻しの保存はメモリの中だけで、ファイルには書かない。

## 9. 決めた点（2026-12-11、作者が「おすすめで決めて理由を Issue に残す」と任せたため、すべておすすめで決定。起きてから見直せる）
- **#1427 当時の決定。3（間隔・保持・回数・待ち）・4（記録する戦闘）・9・10（`battle_rewind(seconds)`）は §10（#1447）で置き換えた。**
1. **戻す範囲は戦場全体**（§1 の A）。既存の `restore_checkpoint` がそのまま使え、食い違いが起きない。部分的な巻き戻しは後から同じ記録で作れる。
2. **記録は C++ の計算の状態＋経験値＋城攻め CPU の計画だけ**。GDScript の重い途中保存（地図の文字列化・照合値）は毎秒には使わない。
3. **間隔1秒・保持10秒・上限64MB・1戦闘3回・待ち3秒**。1秒なら大きな戦場（256×256・1280体）でも記録は約3ms/秒、10件で約13MB。秒の単位で戻すので時間制限の補いもずれない。
4. **記録するのは巻き戻しを使える戦闘だけ**。ふつうの戦闘の速さとメモリを変えない。
5. **時計を2つに分け、物語の時計（`sim.tick`）は戻さない**。会話・イベント・ギミックが二重に起きない。巻き戻しを使わない戦闘は今と全く同じ。
6. **経験値・レベルは戻す**。倒し直しによる稼ぎを防ぎ、C++ の能力の加算とずれない。
7. **会話・イベントの一回きりの印・合図・ギミックの進み・時間制限の残りは戻さない**。物語は「起きたことは起きた」、時間制限を延ばす抜け道を作らない。
8. **地形の変化・召喚・予備隊・覚醒・地図の切り替え・台本からの指示（技の予約を含む）・当たり判定のギミックは「区切り」**（それより前へ戻れない）。戻すと GDScript 側とずれる出来事を、戻さずに安全に扱う一番小さな方法。
9. **呼べるのは命中時の Lua と補助の技の Lua だけ**（C++ の計算の外で動く場所）。要求は刻みの最後に1回だけ実行。
10. **新しい技の欄は作らず、Lua で書く**（`battle_rewind(seconds)` など「分野_動作」の3関数）。
11. **見た目は青い膜と文字だけ**。音・逆再生の演出は後回し。
12. **C++ は変えない**。Windows の dll の作り直しと作者の起動確認が要らない。

## 10. 作り直しで決めた点（2026-12-12、#1447）
1. **技を使った時だけ保存し、使い手が倒れたら1回だけ戻る**（作者の言葉どおり）。1秒ごとの記録はやめた。保存は使い手1人に1つ、上書き可。
2. **戻ったら使い切り、1人1回**。1戦闘の回数（`max_per_battle`）と待ち時間（`cooldown_sec`）は無くした。
3. **何人もいるとき、戻った時より後のほかの人の保存は消える**。同じ刻みに2人倒れたら、いちばん古い保存へ1回。
4. **区切りの後は区切りの刻みの最後に自動で保存し直す**（相談中のおすすめ案。`RESAVE_AFTER_CUT` の1か所で「消える」に変えられる）。
5. **戻るもの・戻らないもの・時間制限の補いは #1427 のまま**。
6. **Lua は `rewind_save()`・`rewind_saved()` の2つ**。`battle_rewind` 系の3関数は作品で使われる前にやめた。
7. **途中保存に巻き戻しの保存は入れない**。読み込むと保存は消える（1人1回の印も消える）。版6の `rewound_ticks` は今のまま。
8. **撤退・勝敗が決まった刻み・区切りと同じ刻みに倒れたときは戻らない**（食い違いを起こさないための一番小さな決まり）。
9. **見た目は文字だけ「◀◀ 時が戻った」に変える**。青い膜はそのまま。
