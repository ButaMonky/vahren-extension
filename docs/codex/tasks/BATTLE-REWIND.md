# BATTLE-REWIND：戦闘の巻き戻しの土台（時間を戻す技のため）

- 元の要望：#1357 の順番3「巻き戻しの土台（既存の `battle_checkpoint.cpp` を使う）」。作者の言葉：「途中セーブ（クイックセーブ）は最後。ただし時間巻き戻しキャラ（技で戦場の時間を数秒戻すようなキャラ）用に、状態の記録・復元の仕組みは欲しい」。
- 設計の分かれ道は、作者が「おすすめで決めて理由を Issue に残す」と任せたため、§9 のとおりおすすめで決定（2026-12-11）。作者は後で見直せる。見直しで変わるのは §9 の項目だけで、段階の分け方は変えずに済むようにしてある。
- 起点：`prototypes-02-09`。段階ごとに 1 Issue・1 PR（§7）。前の段階の取り込み後に次へ。
- **C++ は変えない**（`native/` は全段階で対象外）。Linux .so・Windows .dll の作り直しは不要。
- **イベントエディターのファイルには絶対に触れない**（Codex が作業中）：`scripts/strategy/scenario_event_editor.gd`・`scenario_event.gd`・`scenario_event_view.gd`・`cutscene_editor.gd`、外枠の `strategy_map_editor.gd` も触らない。`scripts/event_runner.gd` も今回は変えない。

## 用語（初心者向け）
- **刻み（tick）**：戦闘の計算の1歩。既定で1秒＝30刻み（`rules.tick_rate`）。
- **リングバッファ**：決まった数だけ入る箱。満杯になったら一番古いものを捨てて新しいものを入れる。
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

## 2. 記録のしかた

### 2.1 リングバッファ（新しいファイル `scripts/battle_rewind.gd`、`class_name` なし・`RefCounted`）
1件のスナップショット（`Dictionary`）：
```gdscript
{
	"native_tick": int,          # C++ の刻み（native.get_tick()）
	"story_tick": int,           # 物語の時計（§3.1）
	"core": PackedByteArray,     # native.capture_checkpoint()
	"growth": Dictionary,        # growth.checkpoint_state()（growth が無い戦闘は {}）
	"siege_plans": Variant,      # siege.plans.duplicate(true)
	"structures": Array,         # 耐久物の状態の名前だけ。list の順に String（"normal"・"damaged"・"burning"・"broken"）。§3.2
	"units": int, "squads": int, # 記録時のユニット数・部隊数（照合用）
	"bytes": int,                # core.size()（メモリ計算用）
}
```
型付きの関数（すべて battle_rewind.gd）：
```gdscript
func setup(rules: Dictionary, tick_rate: int) -> void      # §2.2 の既定値を読み、範囲外は既定値へ
func want_record(native_tick: int) -> bool                 # 前回の記録から interval 刻み以上たったか
func push(snapshot: Dictionary) -> void                    # 入れて、keep 秒より古い分（基準は §2.3）とメモリ上限を超えた分を古い順に捨てる
func pick(native_tick: int, seconds: int) -> Dictionary    # §2.3。無ければ {}
func drop_after(native_tick: int) -> void                  # 戻した先より新しい記録を捨てる（その「未来」は無くなったので）
func cut(reason: String) -> void                           # 区切り。全部捨てる。理由を last_cut に残す（試験と警告用）
func available_seconds(native_tick: int) -> int            # 今から何秒前まで戻れるか（切り捨て）
var used := 0                                              # この戦闘で使った回数
var last_cut := ""
var total_bytes := 0
```

### 2.2 既定値（作品の `rules.json` の `battle_rewind` で上書き可。欄はすべて省略可）
```json
"battle_rewind": {
  "interval_sec": 1,
  "keep_sec": 10,
  "memory_mb": 64,
  "max_per_battle": 3,
  "cooldown_sec": 3,
  "always_record": false
}
```
- `interval_sec`：記録の間隔（整数 1〜5）。1秒にする理由は §9-3。
- `keep_sec`：保持する秒数（整数 1〜30）。戻せる最大の秒数もこれ。
- `memory_mb`：記録の合計の上限（整数 8〜512）。超えたら古い順に捨てる。1件だけで超える場合は記録をやめ、`push_warning` を1回だけ出す（以後その戦闘では巻き戻せない）。
- `max_per_battle`：1戦闘で巻き戻せる回数（整数 0〜99。0 は禁止）。
- `cooldown_sec`：巻き戻した後、次の巻き戻しを受け付けない時間（物語の時計で数える）。実際には `max(cooldown_sec, 戻した秒数)` 秒。巻き戻した直後に同じ技がまた撃てて無限に戻り続けるのを防ぐ（技の待ち時間も一緒に戻るため）。
- `always_record`：true なら、巻き戻しを使う技が無くても記録する（試験・デバッグ用）。
- 範囲外・型違いの値は既定値にして `push_warning`。

### 2.3 記録する・選ぶ規則
- **記録するのは「巻き戻しを使える戦闘」だけ**：出撃時に、その戦闘で読み込んだ `on_hit_lua`（補助の技の Lua を含む）の本文に `battle_rewind(` が含まれるか、`always_record` が true のとき。それ以外の戦闘では `capture_checkpoint` を一度も呼ばない（今の戦闘の速さを変えない）。
- 記録の時点：`battle_sim.gd` の `step()` の最後（勝敗が決まっていない間だけ。途中の早期 return でも飛ばさない。§4.1）。`want_record(native_tick)` が true のとき。戦闘開始時（`finish_setup` 後の最初の刻みの前）にも1件記録する。
- `native.capture_checkpoint()` が空（Lua 発動の予約が残っている等）なら、その刻みは飛ばし、**次の刻みでまた試す**（間隔を待たない）。
- **古さの基準（push）**：入れる記録の `native_tick`（＝その時点の今の刻み）を基準にし、`新しい記録.native_tick - 古い記録.native_tick > keep_sec * tick_rate` のものを古い順に捨てる。今の刻みとは別に「最新の記録」を基準にはしない。このため、記録が空で飛ばす状態が `keep_sec` より長く続くと、次に入れたときに古い記録が全部捨てられ、しばらく巻き戻せない（`available_seconds` は 0）。これは「戻せる最大は `keep_sec`」を守るための仕様とする（ふつう発動の予約は数刻みで消えるので、長く続くことはまれ）。
- `pick(now, seconds)`：`target = now - seconds * tick_rate`。`native_tick <= target` の記録のうち一番新しいものを選ぶ。無ければ一番古い記録（`native_tick < now` のときだけ。つまり「戻れるところまで戻る」）。記録が無いか、一番古い記録が今と同じ刻みなら `{}`。**`now - native_tick > keep_sec * tick_rate` の記録は選ばない**（push の後に記録が飛ばされ続けた場合でも、`keep_sec` より前へは戻らない）。`available_seconds(now)` も同じ条件で数える。
- 戻した後：`drop_after(戻した先の native_tick)`。戻した先の記録自体は残す（続けてもう一度戻すとき使える）。前回記録の刻みは戻した先の刻みにする。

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
- 途中保存（ファイル）：`_rewound_ticks` が 0 でないときだけ、`capture_checkpoint()` の payload に `"rewound_ticks": int` と `"rewind_used": int` を入れ、その場合だけ `"version"` を 6 にする（`CHECKPOINT_VERSION := 6`）。0 のときは今と同じ版5の形で書く（C++ の「使うときだけ版を上げる」と同じ考え方）。読み込みで欄が無ければ 0。負の値・型違いは読み込みを拒否（既存の `_checkpoint_error`）。**`rewound_ticks` の読み込みと `_rewound_ticks` への代入は、`_restore_checkpoint_state` の中で `gimmicks.restore_person_orders`・`restore_result_signals` を呼ぶより前、かつ `_pull()` より前に行う**（上の表の1行目）。検査用の候補（`candidate._restore_checkpoint_state`）でも同じ順にする。リングバッファ自体はファイルに保存しない（読み込み直後は巻き戻せない）。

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
- 時間制限がある戦闘では、戻した後に「残り時間」が戻す前と同じか少し短くなるよう、`native.change_deadline(-ceili(float(戻した刻み数) / tick_rate))` を呼ぶ（秒単位でしか変えられないので、1秒未満は切り上げ＝プレイヤーに不利な側へ寄せる）。
- 「時間制限が無い」の判定は `get_deadline_ticks()` の戻り値の意味を段階①で確かめ、無い戦闘では呼ばない（呼ぶと新しく制限ができてしまうため）。確かめた結果を PR に書く。

### 3.4 区切り（ここより前へは戻れない）
次のどれかが起きたら `rewind.cut(理由)` で記録を全部捨て、その刻みの最後に新しく1件記録する。
1. 地図の切り替え（`switch_map`）。
2. C++ の地形を変える呼び出し（`set_cells`・`set_gate_cells`・`set_layer_cells`、門の開け閉め `gates_closed` の変更、ギミックの地形変化・物の変化、耐久物・景観が壊れてマスが変わったとき＝`structures.step`・`scenery.step` で `broken_cells` が空でないとき）。理由：地形はスナップショットに入っていて戻るのに、GDScript の地図（`map.heights` 等）とギミックの進みは戻らないため。耐久物の状態の名前だけが変わる（マスが変わらない）ときは区切らず、記録から書き戻す（§3.2）。
3. ユニット数・部隊数が増えたとき（召喚・予備隊の到着・耐久物の登録）。`step()` の最後で `native.unit_count()`・`squad_count()` が直前の記録より大きければ区切る。理由：表示側が「ユニットは増えるだけ」を前提にしているため。
4. 覚醒（`transform_unit`）。
5. 台本・ギミックからの部隊への指示。`gimmick_runner.gd` の台本の指示を実行する所（:258-306、その刻みの `_person_orders` を取り出して1件以上実行したとき）で1回区切る。対象は全種類：`person_withdraw`・`person_follow`・`person_release`・`person_hold`・`person_control`・`person_march`・`person_arrival`、台本からの勝敗の決定（`battle_finish`）、時間制限の変更（`deadline_change`）、**台本の技の予約**（`person_skill`・`person_skill_area`・`defeated_skill` → `battle_sim.gd` の `use_person_skill`・`use_person_skill_at`・`use_defeated_skill`（:1086-1143）が C++ の `queue_person_skill` 系で発動の予約 `scripted_casts` を足す）。理由：指示は GDScript 側で消費済み（戻らない）なのに、C++ 側の命令・予約は記録へ戻すと消えるため。
6. **当たり判定のギミック**（`gimmick_runner.gd` の `_add_hazard`、:597-609）。当たり判定は C++ のスナップショットに入る（`battle_checkpoint.cpp` の `hazards`）ので、記録の後に足した当たり判定は戻すと消えるのに、ギミックの開始（`started`）は戻らない。`_add_hazard` の中で `native.add_hazard` を呼んだ後に区切る。記録より前に足した当たり判定は記録に入っているので、戻すとその残りの時間がもう一度効く（戦場の出来事として戻る。区切らない）。
- 段階①の PR では、`battle_sim.gd`・`gimmick_runner.gd`・`structures.gd`・`scenery.gd`・`siege_ai.gd` から C++ の状態を変える呼び出しを全部 grep し、「区切る／区切らない」の表を PR に載せる。区切らないのは「戦闘そのもの」の操作だけ：プレイヤーと CPU の命令、命中時 Lua の状態のかけ外し、経験値によるレベルの加算（どれも一緒に戻るので食い違わない）。
- 区切った理由は `rewind.last_cut` に残す。巻き戻しが「0秒」で失敗したとき、デバッグ表示や警告で理由が分かるようにする。

## 4. 呼び出し口

### 4.1 battle_sim.gd の関数
```gdscript
# 戻す要求を受け付ける（すぐには戻さない）。受け付けたら true。
func request_rewind(seconds: int, source_unit := -1) -> bool
# 今の刻みの最後に1回だけ実行する。戻した秒数（切り捨て）を返す。0 は戻れなかった。
func _apply_rewind_request() -> int
func rewind_available_seconds() -> int   # 今から戻れる秒数（回数切れ・待ち中・勝敗決定後は 0）
func rewind_left() -> int                # この戦闘で残りの回数
func rewind_cut(reason: String) -> void  # §3.4 の区切り。記録していない戦闘では何もしない。gimmick_runner.gd・structures.gd・scenery.gd からはこれを呼ぶ
```
- **`step()` の早期 return に注意**：今の `step()` は途中（:1371-1374、`if not want_events and not has_hit_lua and not counts_growth: return`）で抜ける。巻き戻しの処理（ユニット数・部隊数の区切りの判定 → 要求の実行 → 記録）は、この return より前でも後でも**毎刻み必ず1回**通るようにする。やり方は、これらをまとめた小さな関数（例 `_rewind_end_of_step()`）を作り、早期 return の直前と `step()` の最後の両方で呼ぶ（return した刻みは命中時 Lua も経験値の処理も無いので、順番 §4.1 は崩れない）。`always_record` だけの戦闘（命中時 Lua も成長も無い）は毎刻みこの return を通るので、ここを漏らすと試験①が記録0件で落ちる。
- 受け付けない（false）：勝敗が決まった後、回数切れ、待ち中（§2.2 `cooldown_sec`）、`seconds` が 1〜`keep_sec` の整数でない、記録していない戦闘。
- **1刻みに1回だけ**：同じ刻みに2つ以上の要求が来たら最初の1つだけ使う（範囲技で何人にも当たったときなど）。
- 実行の順番：`step()` の最後、命中時 Lua・経験値の処理・区切りの判定の**後**、記録の**前**。
- 実行の中身：`pick` → `native.restore_checkpoint(core)`（失敗したら何も変えずに 0 を返し `push_warning`）→ `growth.restore_checkpoint(growth)` → `siege.plans` → 耐久物の状態の名前を書き戻す（§3.2。変わったものだけ `object_state` の通知を後で足す）→ `auto_teams` を C++ へ入れ直す → `_rewound_ticks` を足す → 時間制限の補い（§3.3）→ `_sync_unit_info(0, native.unit_count())`・部隊の顔ぶれの取り直し・`_pull()`（`_finish_checkpoint_restore` の後半と同じ処理。共通にできるなら小さな関数に切り出してよい）→ `events`・`order_log`・`siege.log` を空にする → `view_events.append({"type": "rewind", "seconds": 戻した秒数, "source": source_unit})` と耐久物の `object_state` の通知 → `drop_after`・`used += 1`。
- 戻した先の記録のユニット数・部隊数が今と違ったら（区切りの漏れ）、戻さずに 0 を返し、記録を全部捨てて `push_warning`。

### 4.2 Lua の関数（「分野_動作」の命名）
`scripts/skill_hit_lua.gd` の api に足す（命中時の Lua と補助の技の「かけたときの Lua」の両方で使える）：
- `battle_rewind(seconds)`：戻す要求。すぐには戻らない（この刻みの最後に戻る）。`seconds` は 1 以上の整数（小数は切り捨て、数でなければ Lua のエラー）。戻り値なし。要求は1回の実行で1つまで（2つ目以降は無視）。
- `battle_rewind_ready()`：今から戻せる秒数（0 は戻せない）。読むだけ。
- `battle_rewind_left()`：この戦闘で残りの回数。読むだけ。
- 結果の受け渡しは既存と同じ「要求の一覧」の形：`evaluate()` の戻り値に `"rewind": {"seconds": int}` を足し、GDScript が `request_rewind(seconds, 攻撃側のユニット)` を呼ぶ。読む関数は既存の `read(...)` の仕組みで `rewind_ready`・`rewind_left` を足す。
- **呼べない場所**（関数を定義しない＝呼ぶと「関数が無い」エラー）：発動条件の Lua（`cast_lua`）、状態の周期 Lua、対象を選ぶ Lua（`pick_lua`）、ギミックの開始条件 Lua、地形の Lua（`battle_start_lua`）。理由：前の3つは C++ の計算の途中で呼ばれ、そこで状態を入れ替えると壊れるため。開始条件は判定だけの場所のため。
- 作者向けリファレンス（`scripts/strategy/lua_author_reference.gd`）に3つの関数と例を足す。

### 4.3 技のデータからの使い方（新しい欄は作らない）
「時間を戻すキャラ」は、既存の補助の技＋Lua で作る（例）：
```json
"battle_skills": {
  "time_rewind": {
    "kind": "ally_buff",
    "reach": 1,
    "target": {"base": "self", "shape": "circle"},
    "cooldown": 40,
    "cast_lua": "return caster_hp() / caster_max_hp() < 0.3",
    "on_hit_lua": "if battle_rewind_ready() >= 5 then battle_rewind(5) end"
  }
}
```
- `caster_hp()`・`caster_max_hp()` は今の発動条件の Lua（`skill_cast_lua.gd`）にある関数。`battle_rewind_ready()` は発動条件の Lua では呼べない（§4.2）ので、残りの確認は `on_hit_lua` 側で行う。欄名・`target` の書き方（自分だけにかける指定）は段階②で今の `combat_skill.gd`（`TARGET_BASES`・`TARGET_SHAPES`・`_valid_ally_buff`）に合わせて直し、同じ JSON を試験データにする。
- 発動条件の Lua の `battle_tick()` は C++ の刻み（巻き戻しで戻る）を返す。リファレンスにその旨を1行足す。
- 攻撃の技の `on_hit_lua` に `battle_rewind(3)` と書けば「当てると時間が戻る」技にもなる。
- ギミックやイベントからの巻き戻しは今回作らない（イベントエディターが作業中のため。§8）。

### 4.4 巻き戻した後の見た目（最小限）
- `main.gd` が `view_events` の `"rewind"` を受け取り、画面全体に薄い青の膜（`ColorRect`、透明度 0.35 → 0、0.4秒）と、画面上部中央に「◀◀ n秒もどった」の文字（1.2秒で消える）を出す。新しいファイル `scripts/battle_rewind_effect.gd`（`CanvasLayer` の子）に作り、`main.gd` は生成と呼び出しの数行だけ。
- ユニット・弾・設置技の絵は C++ の状態を毎コマ読んでいるので、そのまま正しい位置に描かれる（段階③で確かめる）。倒れていたユニットが生き返ったときに倒れた絵のまま残らないことも確かめる。
- 音は今回付けない（§8）。

## 5. 触るファイル（段階ごと）
- 共通の禁止：`native/` 全部、`SConstruct`、イベントエディター4ファイル、`strategy_map_editor.gd`、`scripts/event_runner.gd`、既存の合格試験の期待値。
- ①：`scripts/battle_rewind.gd`（新規）、`scripts/battle_sim.gd`、`scripts/gimmick_runner.gd`（区切りの呼び出しの追加と、`_add_hazard` で C++ へ渡す刻みから `_rewound_ticks` を引く直しだけ。§3.1 の表・§3.4）、`scripts/structures.gd`・`scripts/scenery.gd`（区切りの呼び出しと、耐久物の状態の名前の読み書きの小さな関数だけ）、`scripts/strategy/strategy_battle.gd`（:149 の時間制限との比較を `native_tick` にする1か所だけ）、`scripts/battle_growth.gd`（`restore_checkpoint` が巻き戻しに使えない場合の最小の修正だけ）、`tests/check_battle_rewind.gd`（新規）、`tests/bench_battle_rewind.gd`（新規）。
- ②：`scripts/skill_hit_lua.gd`、`scripts/battle_sim.gd`（要求の受け渡しだけ）、`scripts/strategy/lua_author_reference.gd`、`tests/check_battle_rewind_lua.gd`（新規）、試験用の作品データ（`tests/` の下に置く。既存の作品データは変えない）。
- ③：`scripts/battle_rewind_effect.gd`（新規）、`scripts/main.gd`（生成と `view_events` の受け取りの数行）、`tests/render_battle_rewind.gd`（新規）。

## 6. 合格試験

### ①（`tests/check_battle_rewind.gd`、headless。`always_record: true` の規則で、小さな戦場を作って刻みを進める）
1. 記録：12秒進めると記録は 11 件（`keep_sec` 10・間隔1秒）、一番古いのは 10 秒前。`total_bytes` が各記録の合計と同じ。
2. 戻す：3秒前に記録した時点の `get_positions()`・`get_hp()` を控えておき、`request_rewind(3)` の後の刻みで値が完全に同じ。`native_tick` は 90 刻み戻り、`sim.tick` は戻らない（増え続ける）。`remaining_seconds()` が `native_tick` で数えた値になる。
   - 2-2（巻き戻し後にギミックの当たり判定を作る）：巻き戻しの後に始まる当たり判定のギミック（`t0` 1秒・`t1` 3秒）を置き、C++ に渡った当たり判定が物語の時計で開始から1秒後〜3秒後に効く（`_rewound_ticks` 分ずれない。範囲内のユニットの体力が減り始める刻みと止まる刻みで確かめる）。景観に渡した分は物語の時計のまま。
3. 生き返り：記録の後に倒れたユニットが `alive == 1` に戻る。経験値・レベル・C++ の最大体力が記録時の値と同じ。
4. 物語：記録より後に一度起きたイベント（試験用の `stage_events`）が、戻した後に二度起きない。戦闘の合図が消えない。
5. 時間制限：戻す前の残り刻み数を R とすると、戻した後の残りは `R - 30 < 残り <= R`。時間制限の無い戦闘では締め切りが作られない。
6. 区切り：地形を変えるギミック／召喚／地図の切り替え／当たり判定のギミック（`_add_hazard`）／台本の指示（`person_hold` など）／台本の技の予約（`person_skill`）のそれぞれで、記録が1件（区切りの後の記録）だけになり、`last_cut` に理由が入る。区切りの直後に `request_rewind(5)` しても区切りより前へは戻らない。
7. 制限：4回目は `max_per_battle` 3 で拒否。戻した直後は `max(cooldown_sec, 戻した秒数)` 秒拒否。0・11・-1 秒は拒否。勝敗が決まった後は拒否。同じ刻みの2つ目の要求は無視。
8. 記録の上限：`memory_mb` を小さくすると件数が減る。1件で超える大きさなら記録をやめ、警告は1回だけ。
9. 発動の予約が残る刻み（`capture_checkpoint` が空）では記録を飛ばし、次の刻みで記録する。
10. 記録しない戦闘：巻き戻しの技が無く `always_record` も無い戦闘では `capture_checkpoint` が一度も呼ばれない（呼び出し回数を数える差し替えで確かめる）、`sim.tick == native_tick` のまま。
11. 途中保存（ファイル）：巻き戻しを使った後の保存は版6で `rewound_ticks` を持ち、読み込むと `sim.tick` と `native_tick` が保存時と同じ。使っていない戦闘の保存は今と同じ版5。版5の古い保存も読める。**巻き戻し後に保存→読み込み→刻みを進めても、台本の指示（例：`person_hold`、巻き戻しより前に実行済みのもの）が再度出ず、まだの指示と結果の合図は予定の物語の時刻に1回だけ出る**（`restore_person_orders`・`restore_result_signals` に物語の時計を渡していることの確認）。
12. 失敗しても壊れない：壊したバイト列を入れた記録へ戻そうとすると 0 が返り、戦闘の状態（位置・体力・刻み）は変わらない。
13. 耐久物の状態：記録の後に耐久物が「傷んだ」「燃えている」（マスが変わらない設定）になってから戻すと、状態の名前が記録時の値に戻り、`object_state` の通知が出る。次の刻みで `structures.step` が状態を変えない（体力と食い違わない）。
14. 記録の古さ：`capture_checkpoint` が空の状態を `keep_sec` より長く続けた後は `available_seconds` が 0 で、`keep_sec` より前の記録へは戻らない（§2.3）。
15. 早期 return：命中時 Lua も成長も無く `want_events` も false の戦闘でも、`always_record` なら毎秒記録される（§4.1）。
- `tests/bench_battle_rewind.gd`：既存の大きな戦場（`bench_coalition_battle.gd` と同じ作品）で、記録1回・復元1回の時間と1件の大きさを表示する（合否は付けず、PR に数値を貼る）。

### ②（`tests/check_battle_rewind_lua.gd`、headless）
1. `on_hit_lua` の `battle_rewind(2)` で、その刻みの最後に2秒戻る。補助の技の「かけたときの Lua」からも同じ。
2. 範囲技で5人に当たっても戻るのは1回だけ。
3. `battle_rewind_ready()`・`battle_rewind_left()` が §4.1 の関数と同じ値を返す。
4. `cast_lua`・周期 Lua・`pick_lua` で `battle_rewind` を呼ぶと Lua のエラー（関数が無い）になり、戦闘は止まらない（既存の警告の仕組みで1回だけ警告）。
5. `battle_rewind("abc")`・`battle_rewind(0)` はエラーまたは拒否で、戻らない。
6. §4.3 の例の技データを試験の作品に入れ、体力が減ったときに実際に戻る。
7. `lua_author_reference.gd` に3つの関数が載っている（既存のリファレンス試験の形で）。

### ③（`tests/render_battle_rewind.gd`、描画あり）
1. 巻き戻しの後、青い膜と「◀◀ n秒もどった」が出て、1.2秒後に消える（画面の写しを `tests/` の既存の撮影の形で保存）。
2. 生き返ったユニットが立った絵で描かれ、消えた飛び道具が残らない。
3. 入力の画面は増やさないので、マウス入力の試験は不要（入力を足す場合は `root.push_input` で実際の入力を流す試験を付ける。#1354 の教訓）。

### 全段階の回帰
- 既存の途中保存の試験：`check_battle_checkpoint.gd`・`check_checkpoint_after_switch.gd`・`check_checkpoint_flood.gd`・`check_checkpoint_objects.gd`・`check_lazy_checkpoint.gd`・`check_valley_stage_checkpoint.gd`。
- Lua・成長：`check_skill_hit_lua.gd`・`check_extended_skill_hit_lua.gd`・`check_strike_hit_lua.gd` と成長の試験一式（`docs/claude/build-and-test.md` の手順で全体を流し、成功・失敗の数を PR に書く）。
- C++ 単体試験（`native/core_tests/*.cpp`、組み立ては `unit_growth_test.cpp` の先頭の1行と同じ）は C++ を変えないので結果が変わらないこと。

## 7. 段階（1 Issue・1 PR ずつ）

| 段階 | 目的 | 作業ブランチ（例） | 依存 | 担当の目安 |
|---|---|---|---|---|
| ① 記録と復元の土台 | リングバッファ、時計を2つに分ける、区切り、`request_rewind`、途中保存の版6 | `claude/rewind-1-core` | なし | implementer（時計の分け方の表と区切りの表は architect が確認） |
| ② Lua と技 | `battle_rewind` 等の Lua、技データの例、リファレンス | `claude/rewind-2-lua` | ① の取り込み後 | implementer |
| ③ 見た目 | 青い膜と文字、描画の試験 | `claude/rewind-3-view` | ① の取り込み後（② と並べてよい：ファイルが分かれている） | lightweight-worker（試験は test-runner） |

- 各段階の Issue 番号は作成時に #228 と #1357 に記録する。各 PR は reviewer の独立レビューの後、作者または指名された取り込み担当が取り込む。

## 8. 今回作らないもの（将来の候補）
- 特定の部隊だけ・特定ユニットだけの巻き戻し（§1 の B・C）。同じ記録から値を読めば作れる。
- 区切りを減らす改良（召喚の後でも戻せるようにする等）。表示側の「増えるだけ」の前提を変える必要があり、範囲が大きい。
- ギミック・イベントからの巻き戻し（イベントエディターの作業が終わってから）。
- 巻き戻しの効果音、巻き戻し中の逆再生の演出。
- クイックセーブ（#1357 の順番どおり最後）。今回の記録はメモリの中だけで、ファイルには書かない。

## 9. 決めた点（2026-12-11、作者が「おすすめで決めて理由を Issue に残す」と任せたため、すべておすすめで決定。起きてから見直せる）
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
