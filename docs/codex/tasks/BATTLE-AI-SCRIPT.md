# BATTLE-AI-SCRIPT：戦闘の AI を Lua のファイルで差し替え・追加する（#2438）

- 元の要望：#2438「戦闘の AI を Lua のファイルで差し替え・追加できるようにする」。#228・#639 に記録する。
- 目的：作品の作者が、**後からいろいろな戦術・AI をファイル（Lua の台本）で足せる**ようにする。エンジン（C++・GDScript）を変えずに、作品ごとの戦い方を増やす入口を作る。
- 置き場所の考え方：台本は組み込みの作戦（軍の作戦 `native/core/battle_army_tactics.cpp`・部隊の作戦 `battle_tactics_*.cpp`・攻城の作戦 `scripts/siege_ai.gd`）を**置き換えない**。その上に**上乗せ**する。台本が何もしなければ、今までとまったく同じ戦いになる。
- 起点：`prototypes-02-09`（設計時の HEAD は `35cf714`）。パスは `prototypes/09_strategy/` から見た形。
- 段階：**段階1（この文書の §1〜§8。実装済み）**と、**段階2（§9。作者決定 2026-12-18。今回は実装しない）**。

## 用語（初心者向け）
- **台本**：この文書では「戦闘の AI の Lua のファイル（または本文）」のこと。軍（陣営 0・1）ごとに1つ持てる。
- **軍・陣営**：戦闘の味方側（0）と敵側（1）。
- **部隊**：隊長＋兵のまとまり。台本では番号（部隊番号）で扱う。**ユニット**は1人ずつの番号。
- **刻み（tick）**：戦闘の計算の1歩。既定で1秒＝30刻み。
- **要求**：Lua の中では値を貯めるだけにして、Lua が正常に終わった後で戦闘側がまとめて適用するもの（技の Lua の `status_apply` と同じ仕組み）。Lua が途中で誤りになったら、その呼び出しの要求は全部捨てる。
- **組み込みの作戦**：エンジンに入っている CPU の動き（敵を狙う・隊列で進む・攻城）。

## 1. 戦闘データの欄 `ai_scripts`

戦闘データ（ステージの JSON。`battle_sim.gd` の `setup` に渡す表）に、次の欄を足す。どれも省略できる。省略したら今までと同じ。

```json
{
  "ai_scripts": {
    "0": {"path": "ai/hold_and_flank.lua", "label": "守って回り込む"},
    "1": {"source": "function on_start(ai)\n  ai.log('開始', #ai.squads())\nend\n"}
  },
  "difficulty": 2
}
```

| 欄 | 型 | 意味 |
|---|---|---|
| `ai_scripts` | 表 | 鍵は陣営 `"0"`・`"1"`（数の 0・1 も可）。それ以外の鍵は誤り（知らせて読み飛ばす） |
| `ai_scripts.<陣営>.source` | 文字 | 台本の本文。64 KiB まで。空は誤り |
| `ai_scripts.<陣営>.path` | 文字 | 台本のファイル。`res://`・`user://`・絶対パス、または相対パス。拡張子は `.lua`、64 KiB まで、UTF-8（頭の BOM は外す） |
| `ai_scripts.<陣営>.label` | 文字（省略可） | 誤りの文と `ai.log` の頭に付ける名前（64 文字まで）。無ければファイル名、それも無ければ「軍0の台本」 |
| `difficulty` | 数（省略可） | 難易度。台本は `ai.difficulty` で読むだけ（エンジンは今は使わない）。数でなければ誤りを知らせて 0 |
| `_ai_script_root` | 文字（内部の欄） | `path` の相対パスの元のフォルダー。無ければ `res://data`。作品フォルダーを入れるのは呼ぶ側（段階2で戦略・ステージの係が入れる） |

- `source` と `path` は**どちらか1つ**。両方・どちらも無いのは誤り。
- 相対パスに `..`・`\`・`:` は使えない（作品フォルダーの外を読ませない）。
- 誤りはどれも**戦闘を止めない**。その軍の台本を使わないだけ（組み込みの作戦で戦う）。誤りの文は `sim.ai_scripts.problems` に入り、Godot の警告にも出る。同じ文は1回だけ。

## 2. 台本の入口（作者が書く関数）

どれも書かなくてよい。書いたものだけ呼ばれる。`ai` は §3 の表。

| 入口 | いつ呼ばれるか |
|---|---|
| 本文の一番外側 | 最初の刻みの前に1回（`on_start` の直前） |
| `on_start(ai)` | 最初の刻みの前に1回 |
| `ai.every(秒, function(ai) ... end)` | 登録してから○秒ごと（§3） |
| `on_unit_down(ai, u)` | ユニット `u` が倒れた刻みの後（敵・味方どちらでも。倒れた人ごとに1回） |
| `on_arrive(ai, s)` | 台本の `ai.move` で動かした部隊 `s` が着いた刻みの後（着いた部隊は組み込みの作戦に戻ってから呼ぶ） |
| `on_move_timeout(ai, s)` | 台本の `ai.move` で動かした部隊 `s` が、持ち時間（§3.1）を過ぎても着かなかった刻みの後（組み込みの作戦に戻してから呼ぶ。`on_arrive` は呼ばない）。戦闘中の地図切替で移動が取り消されたときは、`on_arrive`・`on_move_timeout` のどちらも呼ばずに組み込みの作戦に戻す（#2722） |
| `on_resume(ai)` | 途中保存を読み込んだ後の最初の刻みの前に1回（§5） |

### 1刻みの中の順番（`battle_sim.gd` の `_step_battle`）
1. 刻みの前：天気 → 物語のイベント → ギミック → **台本（初回だけ本文と `on_start`、読み込みの後は `on_resume`）**
2. C++ の1刻み（組み込みの作戦もここで動く）
3. 刻みの後：命中の Lua → 印・レベル上げ → 合図（`battle_hooks.gd`）→ **台本：着いた部隊・持ち時間の過ぎた部隊を戻す → `on_arrive`・`on_move_timeout`（部隊の番号の小さい順） → `on_unit_down` → 時刻の来た `ai.every`**
- 両方の軍に台本があるときは、陣営の番号の小さい順（0 → 1）。`ai.every` は登録順。辞書の並び順には頼らない。
- 勝敗が決まった後は呼ばない。

## 3. 使える関数

### 3.1 AI だけの部品（`ai.名前`。`ai:名前(...)` の書き方も可）

| 関数 | 戻り値 | 説明・誤り |
|---|---|---|
| `ai.team` | 整数 | この台本の陣営（0 か 1） |
| `ai.difficulty` | 数 | 戦闘データの `difficulty` |
| `ai.memo` | 表 | 覚えておく値の入れ物。戦闘の間ずっと残り、途中保存にも入る（§5） |
| `ai.squads()` | 部隊番号の配列 | この軍の生きている部隊（建物・召喚物の部隊は入れない。番号の小さい順） |
| `ai.enemy_squads()` | 部隊番号の配列 | 敵の生きている部隊（同上） |
| `ai.leader(s)` | ユニット番号か `nil` | 部隊の今の隊長。全滅していれば `nil` |
| `ai.troops(s)` | ユニット番号の配列 | 隊長以外の生きている兵（部隊の並び順） |
| `ai.squad_of(u)` | 部隊番号か `nil` | ユニットのいる部隊。倒れていれば `nil` |
| `ai.move(s, x, y[, 秒])` | 真偽 | 部隊 `s` を地点 (x, y)（マス）へ動かす要求。着くまでは台本の命令に従い、組み込みの作戦・攻城の作戦は上書きしない。着いたら組み込みの作戦に戻り `on_arrive`。動かせない部隊（敵・人の操作の軍・建物・召喚物・ギミックの待機や付いて行く部隊・全滅）は `false`。4つ目の**持ち時間**（下）を過ぎても着かなければ、組み込みの作戦に戻り `on_move_timeout` |
| `ai.move_to_unit(s, u[, 秒])` | 真偽 | `u` の今いる所へ `ai.move`。`u` が倒れていれば `false`。持ち時間は `ai.move` と同じ |
| `ai.moving(s)` | 真偽 | 台本の移動の途中か |
| `ai.release(s)` | 真偽 | 台本の移動をやめて、すぐ組み込みの作戦に戻す。動かしていなければ `false` |
| `ai.every(秒, fn)` | 番号 | ○秒ごとに `fn(ai)`。秒は 0 より大きく 3600 以下。刻みに直すときは切り上げ（最低1刻み）。動いているものは軍ごとに 32 件まで |
| `ai.cancel(番号)` | 真偽 | `ai.every` を止める |
| `ai.rand(n)` | 整数 | 戦闘の乱数で 0〜n−1。n は1以上の整数（`math.random` は使えない） |
| `ai.seconds()` | 数 | 戦闘が始まってからの秒（巻き戻しでも戻らない時計） |
| `ai.is_player()` | 真偽 | この軍を人が操作しているか。人の操作の軍では台本は動くが、部隊は動かせない |
| `ai.is_attacker()` | 真偽か nil | この軍が戦闘の攻め手なら `true`、守り手なら `false`。攻め手・守り手の区別が無い戦闘（ステージ制など。戦闘データに `_attack_team` が無い）は `nil`。戦略マップの戦闘は `strategy_battle.gd` の `build_stage` が `_attack_team` を入れる |
| `ai.battle_event("名前")` | なし | 戦闘のイベント（会話など）を要求する。技の Lua の `battle_event`（[BATTLE-HOOKS.md](BATTLE-HOOKS.md) §4）と同じ仕組みで、終わるまで戦闘が止まり、`event_done` の合図が出る。名前は1〜64バイト、1回の呼び出しで1件まで（2件目は誤り）。`battle_event("名前")` とも書ける。途中保存の形を変えないため、要求のユニット・技はこの軍の最初の生きている部隊の隊長とその兵種で代用する（隊長がいなければ要求は捨てて誤りを知らせる）。呼び出しが誤りで終われば要求も捨てる |
| `ai.say(u, 文)` | なし | ユニット `u`（話す人）の台詞を、既存の台詞の窓（`line` の知らせ）で出す。戦闘は止まらない。1〜200バイト、1回の呼び出しで8件まで。画面が台詞を読む設定（`play_classic_sounds`）のときだけ出る。話す人が要るので `ai.say(文)` ではなく `ai.say(u, 文)` |
| `ai.log(...)` | なし | 確かめ用の文。Godot の出力と `sim.ai_scripts.logs` に出る（1回の呼び出しで 16 行まで） |

- 部隊番号・ユニット番号が0以上の整数でないときは誤り。`x`・`y` が数でないときも誤り。
- **移動の持ち時間**（崖に囲まれた所など、通れない地点へ向かった部隊がずっと台本の命令に縛られないための安全策。§8-1）：
  - 省略：見積もりの時間＝（隊長から行き先までの直線の距離 ÷ 部隊の生きている人で一番遅い移動の速さ（`unit_stat(u, "move")`、下限 0.1））× **3** ＋ **5 秒**。3倍は回り道（崖・川・味方をよける）と地形で遅くなる分、5秒は歩き出す前の隊列の組み直しと近い行き先で見積もりが短すぎる分の余裕。
  - 数を書く：その秒（0 以上 3600 以下。刻みに直すときは切り上げ）。`0` は無制限（着くまでずっと台本の命令に従う。作者が自分で `ai.release` する前提）。負の数・3600 を超える数・数でない値は誤り。
  - 時間は戦闘が始まってからの時計（巻き戻しでも戻らない）で数える。
- 部隊の命令（`move`・`move_to_unit`・`release`）は1回の呼び出しで 64 件まで。
- `ai` の欄は書き換えられない（`ai.x = 1` は誤り。覚えておく値は `ai.memo.x = 1`）。

### 3.2 技の Lua と同じ部品（白い一覧 `SHARED`）

技の Lua（`skill_hit_lua.gd`）の部品のうち、技を使う人がいなくても意味のあるものだけを使える。型・戻り値・誤りは技の Lua と同じ（[LUA-QUERY-FUNCTIONS.md](LUA-QUERY-FUNCTIONS.md)・[BATTLE-TARGET-SELECT.md](BATTLE-TARGET-SELECT.md) など）。

- 読み取り：`battle_tick`・`battle_time_left`・`unit_hp`・`unit_max_hp`・`unit_side`・`unit_person`・`unit_type`・`unit_origin`・`unit_alive`・`unit_is_leader`・`unit_is_building`・`unit_is_copy`・`unit_pos`・`unit_distance`・`unit_distance_to`・`unit_has_status`・`unit_stat`・`same_side`・`level_get`・`find_persons`・`person_get`・`person_units`
- 配列の小関数：`pick_random`・`random_int`・`take`・`filter`・`sort_by`・`count`・`contains`・`union`・`except`
- 要求：`status_apply`・`status_remove`・`unit_damage`・`unit_heal`・`unit_skills`・`skill_grant`・`skill_remove`・`skill_copy`・`transform`・`skill_seal`・`skill_unseal`・`skill_sealed`（戻り値なし。`tostring(status_apply(...))` のように値として使うと誤り）
- Lua の基本：`ipairs`・`pairs`・`next`・`type`・`tostring`・`tonumber`、`math` のうち `floor`・`ceil`・`abs`・`min`・`max`・`sqrt`・`huge`・`pi`・`sin`・`cos`・`atan`・`fmod`・`tointeger`・`type`・`maxinteger`・`mininteger`
- 使えないもの：`io`・`os`・`require`・`load`・`math.random` など一覧に無いもの全部（`nil` として見える）。`hit_*`・`timer_*`・`watch`・`fire`・`summon_*` など技を使う人が要るものも使えない。
- 要求の適用の順は技の Lua と同じ（状態 → 体力 → 封印 → 技の付け外し）。その後に部隊の命令。

### 3.3 `select_units{...}`

ギミックの開始条件と同じ決まり（`base` は `"unit"`・`"mark"`・`"person"`）。
- `base = "unit"`：味方・敵は `base_unit` の人から見る。
- `base = "mark"`・`"person"`：味方・敵は**この台本の軍から**見る（`team` は書かなくてよい。書いても台本の軍で上書き）。
- `pick = "random"`（戦闘の乱数で選ぶ）を使ってよい（ギミックの開始条件では使えない）。
- 台本に `select_units` があれば、開始時に人材の番号と目印を登録する（`base = "person"` を使えるようにするため）。

## 4. 上限と誤り

| 上限 | 値 | 超えたとき |
|---|---|---|
| 本文の大きさ | 64 KiB | 読み込まない（誤りを知らせる） |
| 1回の呼び出しの命令数 | 200000 | その呼び出しを止める（要求は捨てる） |
| Lua のメモリ | 軍ごとに 4 MiB | その呼び出しを止める |
| 動いている `ai.every` | 軍ごとに 32 件 | 誤り |
| 部隊の命令 | 1回の呼び出しで 64 件 | 誤り |
| `ai.log` | 1回の呼び出しで 16 行（覚えておくのは全体で 200 行） | 黙って捨てる |
| `ai.memo` の大きさ | 保存の形（テープ）の長さで 20000。文字・数・真偽は1つで2、表は1つで2と数える（数だけの配列ならおおよそ 10000 個） | 途中保存に入れない（誤りを知らせる） |
| 覚えておく誤りの文 | 64 件 | 警告には出る |

- 構文の誤り：その軍の台本は使わない。戦闘は組み込みの作戦で進む。
- 実行中の誤り：その呼び出しの要求（部隊の命令・状態など）を全部捨てる。`ai.memo` の書き換えと `ai.every` の登録は Lua の中のことなので残る。ほかの `ai.every` や次の呼び出しは動く。
- 軍ごとに Lua を別々に作る（片方の軍の台本からもう片方の `ai.memo` は見えない）。技の Lua の Lua とも別。

## 5. 途中保存（`capture_checkpoint`・`restore_checkpoint`）

- 保存の欄 `ai_scripts`（台本が無い戦闘では書かない。保存の版は上げない：#1482 の方針で欄を足すだけ）。
  `{"started": 真偽, "moves": [[部隊, 陣営, 持ち時間の終わりの刻み（−1 は無制限）], ...], "teams": {陣営: {"memo": テープ, "timers": [[番号, 間隔, 次の刻み, 動いているか], ...], "seq": 番号}}}`
  （`moves` の3つ目が無い古い保存は、読み込んだ時の場所から持ち時間を見積もり直す）
- `ai.memo` は文字・真偽・整数・小数・表（鍵は文字・数・真偽）だけ保存する。関数などは保存しない（誤りを知らせる）。表の中に同じ表がある・深すぎるのも保存しない。
- 読み込みの後：まず軍ごとの Lua を**新しく作り直す**（`ai.memo`・`ai.every` の登録を空にする。すでに動いた戦闘に重ねて読み込んでも `ai.every` が二重にならないように）。次に台本の本文と `on_start` を**要求を出さずにやり直して**（`ai.rand` は 0、`pick = "random"` は乱数を使わない近い順、`ai.log` も出さない）、`ai.every` の関数を作り直す。その後で保存した `ai.memo`・`ai.every` の次の時刻・移動中の部隊を戻し、次の刻みの前に `on_resume(ai)` を呼ぶ。
- `on_start` の外（`every` や `on_unit_down` の中など）で登録した `ai.every` は戻せない（誤りの文で知らせる）。必要なら `on_resume` で登録し直す。
- 開戦の前（`on_start` の前）に保存したものは、次の刻みで普通に始まる。
- 巻き戻し（BATTLE-REWIND）で C++ の刻みが戻ったときは、台本で動かしたことのある部隊がまた移動の途中なら見張り直す（持ち時間はその時の場所から見積もり直す）。

## 6. 変えたファイル（段階1）

| ファイル | 変えたこと |
|---|---|
| 新規 `scripts/battle_ai_script.gd` | 台本の係。`battle_sim.gd` からは `setup`・`before_step`・`after_step`・`checkpoint_state`・`restore` だけを呼ぶ |
| `scripts/battle_sim.gd` | 係の作成（`_setup_rest` の最後）・刻みの前後の呼び出し・途中保存の欄・`_gimmick_select_units` の `allow_random` |
| `scripts/skill_hit_lua.gd` | 1回の実行の始めと終わりを `begin_run`・`finish_run` に分け、拡張の入口 `load_driver_extension`・`start_extension`・`call_extension` を足した（技の Lua の動きは同じ） |
| `scripts/siege_ai.gd` | 台本の移動の途中の部隊は攻城の作戦で考えない |
| `native/core/battle_core.cpp` | `order_move` で軍の作戦の進み方（自分の枠へ歩く道）を捨てる（`army_march_stop`）。捨てないと兵が前の枠へ歩き続ける |
| `bin/libbattle.*` | 上の C++ で作り直し |
| 新規 `tests/check_battle_ai_script.gd` | 合格試験（§7） |

- 部品を足すとき：技の Lua の部品を台本でも使えるようにするなら `SHARED` に名前を1つ。AI だけの部品なら `methods` に関数を1つ（戦闘の値を読むなら `_reader` に名前を1つ）。
- 触らないもの：組み込みの作戦の中身（`battle_army_tactics.cpp`・`battle_tactics_*.cpp`）、`SConstruct`、既存の合格試験の期待値。

## 7. 合格試験（headless）

`tests/check_battle_ai_script.gd`（`godot --headless --path prototypes/09_strategy -s tests/check_battle_ai_script.gd`）。部隊3つ（軍0に2つ・軍1に1つ）、`move_style = "classic"`・`vt.army_tactics = true` の戦闘で確かめる。
1. 時刻：台本を読める。`on_start` は開戦の前に1回（`battle_tick` が 0）。`ai.every(1)` は 30・60・90 刻みに呼ばれ、`ai.memo` は残る。
2. 倒れた：倒れた人ごとに `on_unit_down(ai, u)` が1回、`u` は倒れた人の番号。
3. 移動：`ai.move` を受け付ける。着くまで軍の作戦に上書きされない。着いたら `on_arrive(ai, 部隊)`。隊長も部下も台本の地点の近くへ来る。着いた部隊は見張りから外れ、軍の作戦（敵を狙う）に戻る。`move_to_unit` で別の部隊を隊長の所へ動かせる。
4. 読み取り：部隊の一覧・陣営・難易度・人の操作か、隊長・人材 ID・兵種・移動力・部下・ユニットの部隊、`ai.rand`、`select_units`（`base = "unit"` で敵 4、`base = "person"` で味方 8）、`status_apply` の要求が戦闘にかかる、誤りが無い。人の操作の軍は `is_player` が true で `ai.move` は false。
5. 誤り：構文の誤りは知らせて戦闘は進む。実行中の誤り・命令数の超え・使えない部品（`io`）を文で知らせ、戦闘は止まらない。誤りの呼び出しの部隊の命令は使わない。誤りの後も別の `every` は動く。同じ誤りは1回だけ。
6. 途中保存：保存・読み込みできる。読み込みの後に `on_start` の命令・`ai.log` は出ない。`on_resume` で `ai.memo`（表・整数・小数・文字）が戻る。`ai.every` の次の時刻が戻る。`on_start` の中の `pick = "random"` の `select_units` もやり直しで誤りにならず、その結果（memo）も戻る。移動中の部隊も見張り直し、着いたら戻す。
7. ファイル：`user://` の台本・作品フォルダーからの相対パスを読める。相対パスの `..`・無いファイル・陣営 2 は誤り。
8. 重ねて読む：刻みを進めた同じ戦闘に同じ途中保存を2回読んでも、`on_resume` は1回、`ai.memo` は保存した時の値、`ai.every` は二重に呼ばれない。
9. 移動の持ち時間：持ち時間 1 秒の `ai.move` は 30 刻みで時間切れ。崖に囲まれた台地への `ai.move`（省略）は見積もりの時間まで台本の命令のまま、過ぎたら `on_move_timeout`（`on_arrive` は呼ばない）、軍の作戦（敵を狙う）に戻る。負の持ち時間は誤り。
10. 見えない部品と上限：`os`・`debug`・`require`・`load`・`getmetatable`・`string`・`math.random`・`io`・`setmetatable`・`rawget`・`dofile`・`_G` は `nil`。`ai.every` の 33 件目は誤り、`ai.cancel` で止めた `every` は呼ばれない（止めた後・知らない番号は `false`）。部隊の命令は 64 件まで受け付け、65 件目で誤り（その呼び出しの命令は使わない）。`ai.memo` の関数・自分を含む表は保存せず誤りを知らせ、ほかの値は戻る。

回帰（変えたファイルにかかわるもの）：`check_battle_hooks*`・`check_skill_hit_lua`・`check_extended_skill_hit_lua`・`check_target_select_lua`・`check_gimmick_*`・`check_battle_checkpoint`・`check_checkpoint_*`・`check_battle_rewind*`・`check_siege_ai`・`check_ally_buff_skill`・`check_battle_timers`・`check_classic_*`、C++ は `native/core_tests/run_all.sh`（`army_tactics_test` を含む）。

## 8. おすすめで決めた点（作者は後で見直せる）
1. **上乗せにする（置き換えにしない）**：台本が何もしない部隊は組み込みの作戦のまま。台本の移動も「着いたら組み込みの作戦に戻る」、着けない地点でも「持ち時間を過ぎたら戻る」（持ち時間 0 を書いたときだけ無制限）。理由：作者が一部だけ書けば済み、台本の誤りで部隊が止まって動かなくなることが無い。時間切れを `on_arrive` に混ぜず別の入口 `on_move_timeout` にしたのは、`on_arrive` を「着いたら次の地点へ」と書いた台本が、着いていないのに次へ進むのを防ぐため。
2. **軍ごとに台本1つ・Lua も軍ごとに別**：理由：敵味方の台本が互いの覚え書きを見られないようにするため。複数の戦術を混ぜたいときは1つの台本の中で関数を分ける。
3. **見張りではなく出来事で呼ぶ**（開始・○秒ごと・倒れた・着いた・再開）：理由：毎刻み全部の台本を動かすと重い。合図（BATTLE-HOOKS）と同じ考え。
4. **途中保存は「やり直し＋覚え書きを戻す」**：Lua の関数そのものは保存できないので、`on_start` をやり直して `ai.every` を作り直す。理由：作者が保存のための特別な書き方をしなくてよい。
5. **台本の誤りで戦闘を止めない**：知らせて、組み込みの作戦で続ける。
6. **部品は白い一覧で選ぶ**：技の Lua の部品をそのまま使い、作り直さない。ファイルを読む・外へ出る部品は入れない。

## 9. 段階2：実装済み（作者決定 2026-12-18）
戦略の戦闘（`scripts/strategy/strategy_battle.gd` の `build_stage`）が、勢力・拠点の設定から `ai_scripts` を作る。

| 場所 | 欄 | 意味 |
|---|---|---|
| 勢力（`scenario.json` の `factions[]`） | `ai_script`（文字・省略可） | その勢力の軍が使う AI の Lua ファイル。作品フォルダーからの相対パス（`ai/x.lua`）。`res://`・`user://`・絶対パスも可 |
| 拠点（`bases[]`、戦闘の設定） | `ai_script_attack`・`ai_script_defend`（文字・省略可） | その拠点を攻める戦い・守る戦いで、攻め手・守り手が使うファイル。勢力の設定より優先 |

- **決め方**：攻め手・守り手それぞれ「拠点の戦闘の設定 → 勢力の `ai_script`」の順に、最初に空でないものを使う。どちらも空なら入れない（組み込みの作戦だけ。今までと同じ）。
- **入れ方**：`stage["ai_scripts"]` に陣営の番号（`"0"`・`"1"`）で `{"path": ...}` を入れる。作品を開いた場所（`core.portable_work.path` の親フォルダー）があれば `_ai_script_root` に入れる（無ければ `res://data`）。
- **プレイヤーが操作する側には入れない**：台本は CPU の軍だけを動かす。プレイヤーの部隊を勝手に動かさないため。
- **保存形式は足すだけ**：欄が無い・空なら使わない。知らない欄は無視。版は上げない。
- **画面**：勢力の編集画面「戦闘の AI ファイル（Lua）」（`scenario_faction_editor.gd`）、拠点の設定の「この拠点の戦いで使う AI ファイル（Lua）」の攻め手・守り手（`strategy_map_editor.gd`）。空にすると欄ごと消す。
- **配布の書き出し**（`scenario_assets.gd` の `_ai_script_references`）：上の3つの欄が指すファイルは、他の素材と同じく作品の `assets/` へ写して `./assets/…lua` に書き換え、開くとき元の場所に戻す。相対パスは作品フォルダーの中から探して写す（`..`・`\`・`:` は誤り）。`res://` は写さない。
- **試験**：`tests/check_battle_ai_script_stage.gd`（決め方・プレイヤー側・古い作品・編集画面の欄・書き出しと開き直し）。
- **まだ**：`difficulty` を戦略の難易度の設定からつなぐこと（`ai.difficulty` は今も 0）。台本の編集画面・見本。拠点の戦闘の設定を持たない戦い（拠点を持たない戦場）は勢力の設定だけ。

## 10. 今回作らないもの
- 部隊の陣形・速さ・狙う敵の部隊を台本から直接決める部品（必要になったら `methods` に足す）。
- 台本の編集画面・一覧・見本（段階2以降）。
- 戦略マップの CPU（`strategy/core.gd` の `cpu_next`）の台本化。
