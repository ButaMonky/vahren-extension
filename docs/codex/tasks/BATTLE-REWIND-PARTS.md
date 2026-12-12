# BATTLE-REWIND-PARTS：巻き戻しの技を組み立てる汎用の部品（#1468）

- 元の要望：#1468（作者 2026-12-12）。巻き戻しの技（#1447、[BATTLE-REWIND.md](BATTLE-REWIND.md)）を、作者が作りたい形まで**部品の組み合わせで**作れるようにする。
- 作者の方針：「この技を一つの関数で作るのではなく、汎用性の高い関数を複数作って組み合わせることで作れるように」。関数の名前は「分野_動作」。作品名・絵はゲーム本体に入れない（見本の名前は汎用の「時戻しの爆弾」）。
- 起点：`prototypes-02-09`。段階ごとに 1 Issue・1 PR（§7）。設計時の HEAD は `7a1c9cb0`（行番号はこの時点）。
- **触らないファイル（全段階）**：イベントエディター `scripts/strategy/scenario_event_editor.gd`・`scenario_event.gd`・`scenario_event_view.gd`・`cutscene_editor.gd`、外枠 `strategy_map_editor.gd`、`scripts/event_runner.gd`、`SConstruct`、既存の合格試験の期待値（§7 で明記した件数の更新を除く）。
- **§9 の3点は作者に相談中**。おすすめ案で書いてあり、別案に変わっても段階の分け方は変わらないようにしてある。

## 用語（初心者向け）
- **刻み（tick）**：戦闘の計算の1歩。既定で1秒＝30刻み。**C++ の刻み**は巻き戻しで一緒に戻る時計（`sim.native_tick`）。**物語の時計**は戻らない時計（`sim.tick`）。BATTLE-REWIND §3.1。
- **持ち主**：その人が倒れたら時間が戻る、という保存の結びつき先。今までは使い手と同じだった。
- **使い手**：保存の技を使った人（Lua の `hit_attacker()`）。「1戦闘1回」はこの人で数える。
- **時限の印（タイマー）**：ユニットに付ける「この刻みになったらこの Lua を動かす」という予約。
- **封印**：その人の技（攻撃・補助・回復）を出せなくすること。歩くことはできる。
- **要求**：Lua の中では値を貯めるだけにして、Lua が正常に終わった後で戦闘側がまとめて適用するもの（今の `status_apply`・`exp_add` と同じ仕組み）。

## 0. 作者の技の流れと、部品の対応

| 作者の言葉 | 部品 |
|---|---|
| 特定の味方を指定、またはランダムに選んで「憑りつかせる」 | 補助の技 `ally_buff` の対象選び（`pick: "random"` 等、既存）＋かけたときの Lua で `rewind_save(味方)`（§1.1） |
| その間、使い手は自分の技が使えない | `skill_seal(使い手)`（§1.4） |
| 発動した瞬間を記録する | `rewind_save(味方)` の保存（既存の保存の仕組み） |
| その味方が倒されたら、周囲の敵に爆弾を仕掛けて時間を巻き戻す | 技の欄「戻る直前の Lua」`rewind_lua`（§1.2）で `select_units{base = "unit", ...}`（§1.6）と `timer_set`（§1.3） |
| 技は使用不能になり、使い手は技を使える状態に戻る | 「1戦闘1回を使い手で数える」（§1.7）＋`rewind_lua` の中の `skill_unseal(使い手)` |
| 前の時間でその味方が倒された時刻になると、爆弾が爆発して大ダメージ | 印の時刻は C++ の刻み（`rewind_fallen_tick()`）。時刻になると技の欄「印の Lua」`timer_lua` が動き、`unit_damage`（§1.5） |

## 1. 部品（関数の形）

### 1.0 呼べる場所の一覧
場所の略：**命**＝命中時の Lua（`on_hit_lua`）、**補**＝補助の技のかけたときの Lua（`ally_buff` の `on_hit_lua`）、**戻**＝戻る直前の Lua（`rewind_lua`、新）、**印**＝印の Lua（`timer_lua`、新）。
発動条件の Lua（`cast_lua`）・状態の周期 Lua・Luaで選ぶ（`pick_lua`）・ギミックの開始条件・地形の Lua には**どれも置かない**（前の3つは C++ の計算の途中で呼ばれるため。置かない関数を呼ぶと「関数が無い」エラー）。

| 関数 | 命 | 補 | 戻 | 印 | 種類 |
|---|---|---|---|---|---|
| `rewind_save([u])` | ○ | ○ | ×（false） | ○ | 要求（消える側。§2.3） |
| `rewind_saved()`・`rewind_holder()` | ○ | ○ | ○ | ○ | 読むだけ |
| `rewind_caster()`・`rewind_fallen_tick()`・`rewind_to_tick()` | nil | nil | ○ | nil | 読むだけ |
| `timer_set`・`timer_set_after`・`timer_clear` | ○ | ○ | ○ | ○ | 要求（**消えない**） |
| `timer_left`・`timer_now` | ○ | ○ | ○ | ○ | 読むだけ |
| `timer_unit()`・`timer_source()`・`timer_name()` | nil | nil | nil | ○ | 読むだけ |
| `skill_seal`・`skill_unseal` | ○ | ○ | ○ | ○ | 要求（**消えない**） |
| `skill_sealed(u)` | ○ | ○ | ○ | ○ | 読むだけ |
| `unit_damage`・`unit_heal` | ○ | ○ | △（捨てる） | ○ | 要求（消える側） |
| 既存の `select_units`・`unit_*`・`exp_*`・`status_*`・`apply_status`/`remove_status`・`hit_*`・`battle_tick` | ○ | ○ | 読む関数は○、要求は△（捨てる） | ○ | 既存 |

- △＝呼んでもエラーにはしないが、要求は**適用せずに捨て**、その本文につき1回だけ `push_warning("戻る直前のLua（技ID）: unit_damage などの要求は巻き戻しで消えるため使われません。timer_set で戻った後に行ってください。")`。理由は §2.3 の決まり。
- 戻・印では `hit_damage()` は 0。`hit_attacker()`・`hit_target()` は次の値にする（既存の `select_units` の `base = "self"`・`same_side` をそのまま使えるように）：

| 場所 | `hit_attacker()` | `hit_target()` |
|---|---|---|
| 戻 | 使い手（`rewind_caster()`） | 倒れた持ち主（`rewind_holder()`） |
| 印 | 印を付けた人（`timer_source()`） | 印の付いた人（`timer_unit()`） |

- 1回の実行の上限（既存と同じ考え方。超えたら Lua をエラーで止め、その回の要求は全部捨てる）：経験値 16・状態 64（既存）、**印の要求 64、封印の要求 64、体力の要求 64**。命令数 10000（既存）。

### 1.1 rewind_save([u])（変更）
```lua
ok = rewind_save()      -- 持ち主 = 使い手（今までと同じ）
ok = rewind_save(u)     -- 持ち主 = u、使い手 = hit_attacker()
```
- 戻り値：受け付けたら true（この刻みの最後に写す）。受け付けないとき false：
  - 使い手が「この戦闘でもう戻った」（§1.7）・保存の上限で止まっている・勝敗が決まった後・保存の係が無い（エディターの下見を含む）。
  - u が範囲外・倒れている・建物（`fixed`）・**使い手と別の陣営**（§8 の決めた点 4）。
  - 戻の中（巻き戻しの途中で新しく保存しても意味がないため）。
- 誤り：u が 0 以上の整数でない → エラー「ユニット番号は0以上の整数で指定してください」（既存の `unit_number`）。
- 保存の1件（`battle_rewind.gd` の `saves`）は**使い手ごとに1つ**に変える：`saves[使い手] = 1件`、1件に `"holder": 持ち主`・`"caster": 使い手`・`"skill_type": その Lua の技の型番号` を足す。同じ使い手がもう一度保存すると、持ち主が別の人でも前の保存を上書きする。同じ刻みの写しを何人かで共有するのは今のまま。
- 戻る条件は「**持ち主**が倒れた（`alive == 0` かつ体力 0）」に変える。使い手が倒れても保存は残る（持ち主が倒れたら戻り、使い手も保存の時の状態で生き返る）。持ち主が撤退したら保存を捨てる（今と同じ）。
- 写す前に持ち主が倒れたら保存しない（今と同じ。使い手の生死は見ない）。
- 何人も倒れたとき：倒れた持ち主の保存のうち、いちばん古い保存（同じ刻みなら**使い手**の番号の小さい方）へ1回だけ（`oldest` を使い手→持ち主の表で引くように変える）。
- 区切りの後の取り直し（`RESAVE_AFTER_CUT`）は、使い手ごとに同じ持ち主で取り直す。持ち主が生きていなければ取り直さない。
- `rewind_saved()`：使い手（`hit_attacker()`）が保存を持っているか（今と同じ）。
- `rewind_holder()`（新）：使い手の保存の持ち主の番号。保存が無ければ nil。
- `_uses_rewind_lua()`（保存の係を作るかの判定）は、`on_hit_lua` に加えて `timer_lua` の本文も `rewind_save(` を探す。

### 1.2 技の欄「戻る直前の Lua」`rewind_lua`（新）
```json
"rewind_lua": "local fallen = rewind_holder() ..."
```
- 書ける技：`CombatSkill.supports_hit_lua(kind)` が true の技（命中する技と `ally_buff`）。空白だけ・64KiB 超えは技として無効（`on_hit_lua` と同じ検査）。`CombatSkill` の型への写し（:1191 付近の `copy` の作り方）で `rewind_lua` を型の定義へ写す。
- **動く時**：その技の Lua が `rewind_save` で作った保存へ、実際に戻る刻みに1回（§2 の順番）。戻らなかった（勝敗が決まった刻み・区切りと同じ刻み・復元の失敗）ときは動かない。
- **動く状態**：**戻る前**（持ち主が倒れた刻みの終わり）の戦場を読む。`unit_*`・`select_units`・`skill_sealed`・`timer_left` などは戻る前の値。
- 読める値：
  - `rewind_holder()`：倒れた持ち主（この保存の持ち主）。
  - `rewind_caster()`：使い手。
  - `rewind_fallen_tick()`：持ち主が倒れた刻み（**C++ の刻み**。この刻みの `native_tick`）。
  - `rewind_to_tick()`：戻り先の C++ の刻み（保存の `native_tick`）。
  - `battle_tick()`：物語の時計（今と同じ。戻らない）。
- **決まり**：戻の中で出した要求のうち、**巻き戻しでも消えないもの（`timer_set`・`timer_set_after`・`timer_clear`・`skill_seal`・`skill_unseal`）だけ**を、**戻った後**に書いた順に適用する。それ以外の要求（状態・体力・経験値・`apply_status`）は捨てる（§1.0 の△）。理由：戻る前に適用しても復元で消え、戻った後に適用すると「戻る前の状態を読んで決めた値」を別の時点へ当てることになり、作者が予想しにくいため。戻った後に何かしたいときは `timer_set(u, "名前", rewind_to_tick() + 1)` で印を使う（§6 の見本）。
- 誤りで止まったら：要求は全部捨てる。**巻き戻しそのものは行う**（巻き戻しは保存の約束で、Lua は付け足しのため）。本文ごとに1回 `push_warning("戻る直前のLua（技ID）: ...")`。
- 復元に失敗したら（`_rewind_restore` が 0）、戻の要求は適用しない。

### 1.3 巻き戻しでも消えない時限の印（新、汎用）
```lua
timer_set(u, name, at_tick)         -- C++ の刻み at_tick に「印の Lua」を動かす
timer_set_after(u, name, seconds)   -- 今から seconds 秒後（切り上げで刻みに直す。最低1刻み）
timer_clear(u, name)                -- 外す（無ければ何もしない）
left = timer_left(u, name)          -- 残りの刻み数（0 以上の整数）。無ければ nil
now = timer_now()                   -- 今の C++ の刻み（戻ではまだ戻る前の値）
```
- 引数：`u` は 0 以上の整数、`name` は 1〜64 バイトの文字、`at_tick` は整数、`seconds` は 0 より大きく 3600 以下の有限の数。違えばエラー（「印の名前は1〜64バイトの文字で指定してください」等）。
- `at_tick` の範囲：`timer_now() < at_tick <= timer_now() + 3600 × tick_rate`。範囲外はエラー「印の刻みは今より後、1時間以内で指定してください」。**戻の中だけ**は下限を `rewind_to_tick()` にする（戻った後の時計で数えるため。`rewind_fallen_tick()` を指定できる）。
- 1件の中身（GDScript だけが持つ。C++ の保存には入れない）：
  ```gdscript
  {"unit": int, "name": String, "at": int,   # at は C++ の刻み
   "source": int,                            # 印を付けた人（その Lua の hit_attacker）
   "skill": String,                          # 印を付けた Lua の技の型ID（type_ids[型番号]）
   "type": int,                              # その技の型番号。印の Lua はこの型の timer_lua（#1489：人材の技の型は元の兵種と同じIDで別の番号のため、IDで引き直さない）
   "seq": int}                               # 付けた順の通し番号（戦闘の中で増えるだけ）
  ```
- 同じ `(u, name)` に付け直すと上書き（`seq` も新しくなる）。1戦闘で同時に持てる印は **256 件**。超える `timer_set` は適用時に捨てて、1戦闘1回だけ `push_warning`。
- 適用時に `u` が倒れている・範囲外なら捨てる（エラーにしない）。
- **時刻が来たら**：`native_tick >= at` になった刻みの、§2 の位置で、印を外してから**その技の `timer_lua`** を1回動かす。技に `timer_lua` が無い印は、外すだけ（`timer_left` での時間の計測にだけ使える）。
- 時刻が来た時に `u` が倒れていたら、Lua を動かさずに外す。印を付けた人（`source`）の生死は見ない（付けた人が倒れても爆弾は爆発する）。
- 同じ刻みに来た印の順番：`at` の小さい順、同じなら `seq` の小さい順（辞書の並びに頼らない）。1刻みで動かす印の Lua は **64 件まで**。残りは次の刻みに回す（順番はそのまま）。
- 印の Lua の中で付けた印は、早くても次の刻み（`at > timer_now()` のため）。同じ刻みで連鎖しない。
- **巻き戻しとの関係**：印は**巻き戻しで戻らない**（§9 の相談2）。時刻は C++ の刻みなので、`rewind_fallen_tick()` に付けた印は、戻った後に戦闘がその刻みへもう一度来たとき動く＝「前の時間で倒れた時刻」に爆発する。戻る前にもう動いた印は二度動かない。
- 区切り（BATTLE-REWIND §3.4）は印に関係しない（区切りで印は消えない）。
- 巻き戻しの技を使わない技でも使える（例：当てた敵に3秒後に爆発する矢 `timer_set_after(hit_target(), "fuse", 3)`）。

### 1.4 技の封印（新）
```lua
skill_seal(u)        -- u の技を封じる
skill_unseal(u)      -- 戻す（封じていなければ何もしない）
sealed = skill_sealed(u)   -- 封じられていれば true（範囲外は false）
```
- 封じられた人は、**攻撃（隊長は人材の技）・回復の技・補助の技・台本からの技の予約・倒れたときの技を出さない**。移動・部隊の動きは今のまま（射程の中で攻撃を待つ間は立ち止まる。C++ の今の「発動条件が false のとき」と同じ振る舞い）。
- 封印は**回数を数えない**（2回封じても1回の解除で戻る）。時間で切れない（外すには `skill_unseal`。時間で外したいときは印と組み合わせる）。
- 適用時に `u` が範囲外なら捨てる。倒れた人にも付けられる（巻き戻しで生き返ったときに封じられたままにするため）。
- 封印は**巻き戻しで戻らない**（§9 の相談3。おすすめ案）。戻った後も封印の有無はそのまま。
- **C++ を変えずに済むかの調査結果（HEAD 7a1c9cb0）**：
  - 既存の状態（`EffectDef`）には「技を出せない」欄が無い（`native/core/battle_core.h:55-67`。速さ・攻撃・攻撃間隔の倍率と守り・射程の加算だけ）。`cooldown_mul` を大きくしても、次の1回は出てしまう。`atk_mul = 0` でも発動はする（ダメージは最低1）。→ 状態では止められない。
  - 発動条件の仕組み（`SkillCastGate::permits`、`battle_core.h:523-532`）は発動の前に必ず通る（`battle_core.cpp:1200`・`1249`・`1275`・`2421`・`2707`）が、GDScript に渡す呼び出し（`battle_native.cpp:817-822`）は**だれが使うかの番号を渡していない**（型の番号・刻み・体力だけ）。また、封印したい人を前もって知らないので全部の型に印を立てることになり、毎刻み全員分 GDScript を呼ぶので重い。→ GDScript だけでは止められない。
  - **結論：C++ の最小の追加が要る**（段階 A。§7）。Windows の dll と Linux の .so の作り直しと、作者の起動確認が要る。
- C++ の最小の追加（段階 A）：
  ```cpp
  // battle_core.h の Unit に1つ（チェックポイントには書かない。VERSION 29 のまま）
  bool skill_sealed = false;            // 技を封じられている（GDScript が持つ封印の写し）
  // SkillCastGate::permits の先頭
  if (caster.skill_sealed) return false;
  ```
  ```cpp
  // battle_native.cpp
  bool set_unit_skill_sealed(int id, bool sealed);   // 範囲外は false。成功で true
  ```
  - チェックポイント（`battle_checkpoint.cpp`）に書かないので、復元（巻き戻し・途中保存の読み込み）すると `false` に戻る。GDScript が持つ封印の表（`_skill_seals`）を、**復元のたびに全部入れ直す**（§2・§3）。
  - `core_tests` に1本：封じた人は攻撃・回復・補助・予約の技を出さず、外すと出す。チェックポイントの写しと戻しで `skill_sealed` が入らない（バイト列が変わらない）。

### 1.5 unit_damage・unit_heal（新）
```lua
unit_damage(u, amount)   -- 固定の量のダメージ（守り・耐性・高さを無視）
unit_heal(u, amount)     -- 回復（最大体力まで。倒れた人は生き返らない）
```
- 引数：`amount` は 0 以上 99999 以下の有限の数。違えばエラー「体力の量は0から99999までの数にしてください」。
- 適用：Lua が正常に終わった後、書いた順に（§2.2）。`u` が範囲外・倒れていれば捨てる。建物（城門など）にも効く。
- 体力が 0 以下になったら倒れる（C++ の `kill` と同じ。倒れたときの技・隊長の交代・召喚の数え方も通常と同じ）。**勝敗の判定は次の刻みの C++ の計算**で行われる（GDScript の後で倒れるため）。持ち主が倒れたときの巻き戻しは、同じ刻みの最後に起きる（§2）。
- **だれが倒したか・経験値**：その Lua の `hit_attacker()`（命・補＝使い手、印＝印を付けた人）が「当てた人」。GDScript で `[0（命中）, 当てた人, 相手, HIT_SCRIPT, 量]` と、倒れたら `[1（撃破）, 相手, 0, 0, 0]` の行を作り、既存の `growth.read_events(行, self)` に通す。**普通の命中と同じ数え方**（当てた量・撃破・被弾の経験値、召喚物は呼んだ本人、同じ陣営どうしは数えない）になる。`HIT_SCRIPT` は GDScript だけで使う印（C++ の印と重ならない値。段階 D で既存の `HIT_*` と見比べて決める）。回復は経験値を動かさない（既存の回復の技で経験値が動くなら、それに合わせる。段階 D で確かめて PR に書く）。
- 表示：倒れた知らせ（C++ の `EV_DEATH`）は同じ刻みの `get_events` に残るので、倒れる絵は出る。ダメージの数字・爆発の絵は今回出さない（§8）。
- 適用した後、GDScript が持つ写し（`hp[u]`・`alive[u]`）をその人の分だけ読み直す。同じ刻みの後の命中の Lua が古い値で動かないようにするため。
- 周期 Lua の `heal`・`damage`（`effect_period_lua.gd`）はそのまま。周期 Lua には `unit_damage`・`unit_heal` を置かない（C++ の計算の途中のため）。
- C++ の最小の追加（段階 A、封印と同じ PR）：
  ```cpp
  // battle_core.h / .cpp
  float adjust_hp(int id, float delta);   // 勝敗が決まった後・範囲外・倒れた人は 0。体力を [0, 最大] に収め、0 になったら kill。実際に変わった量を返す
  // battle_native.cpp
  float adjust_unit_hp(int id, float delta);
  ```
  - `kill` を刻みの外から呼んでも、隊長の交代・部隊の全滅・召喚の数（`summon_alive`）・倒れたときの技の予約が刻みの中と同じになるかを段階 A で確かめる。違えば `adjust_hp` の中で同じ後始末を呼ぶ。`core_tests` に1本。

### 1.6 select_units の基準に「指定のユニット」（追加、汎用）
```lua
select_units{base = "unit", base_unit = fallen, shape = "circle", radius = 4, side = "enemy", count = 8}
```
- 新しい欄 `base_unit`（0 以上の整数）と、`base` の値 `"unit"`。`base = "unit"` のとき `base_unit` が要る（無い・範囲外はエラー）。ほかの `base` で `base_unit` を書いたらエラー。
- 中身は GDScript だけで作る：`native.select_units(base_unit, 欄の base を "self" にした表)` を呼ぶ（`Battle::select_for_script` は基準の人の生死を見ないので、倒れた人の場所を基準にできる。段階 C で試験で確かめる）。**味方・敵（`side`）と `include_self` は `base_unit` の人から見た向き**。
- 技の欄 `target`（`CombatSkill.TARGET_BASES`）には足さない（Lua の `select_units` だけ）。

### 1.7 「1戦闘1回」を使い手で数える（変更）
- `battle_rewind.gd` の `used` と `can_save` と `consume` を**使い手**の番号で数える。持ち主＝使い手（今の書き方 `rewind_save()`）では今と同じ結果。
- 使い手は戻ったら、この戦闘ではもう `rewind_save` できない（だれを持ち主にしても false）。
- 途中保存の `rewind_used` は今のまま（回数だけ。だれが戻ったかは入らない。BATTLE-REWIND §3.1）。

## 2. 処理の順番

### 2.1 1刻みの中（`battle_sim.gd`。太字が新しい所）
`step()`：
1. `_step_battle()`
   1. 物語の出来事（`stage_events.step`・`gimmicks.step`）。
   2. C++ の計算（`native.step*`）。**封じられた人は発動条件の手前で止まる（C++）**。
   3. `_pull()`・城攻め・景観・耐久物・勝ち条件。
   4. 命中時の Lua・かけたときの Lua（今と同じ位置。要求の適用は §2.2）。
   5. **時限の印（`_fire_timers`）**：`running`（刻みの始めに勝敗が決まっていない）かつ今も `winner == -1` のときだけ。時刻が来た印を §1.3 の順で動かし、要求を §2.2 で適用する。
   6. 経験値のレベル上げ（今と同じ。4 と 5 の撃破の経験値も含めてここで上がる）。
   - 今の「表示も Lua も成長も無ければ早く戻る」所（`_step_battle` の `if not want_events and not has_hit_lua and not counts_growth: return`）より前に 5 を通す、または条件に「印がある」を足す。印がある戦闘で 5 が飛ばされないこと。
2. `_rewind_end_of_step()`（保存の係がある戦闘だけ。今の順番に戻の処理を足す）
   1. 勝敗が決まっていたら：保存の要求を捨てて終わり（**勝敗が先**。今と同じ）。
   2. ユニット・部隊が増えたかの区切り（今と同じ）。
   3. 倒れた**持ち主**を集め、いちばん古い保存を1つ選ぶ（§1.1）。区切りと同じ刻みに倒れた持ち主は戻らない（今と同じ）。
   4. **選んだ保存の技に `rewind_lua` があれば、戻る前の状態で動かす**。消えない要求だけを取っておく。
   5. `_rewind_restore(使い手)`（今の中身）。
   6. **戻れたら**：取っておいた要求を書いた順に適用（印・封印）→ **封印の表を C++ へ全部入れ直す**（復元で消えるため）。戻れなかったら捨てる。
   7. 戻ったらこの刻みの保存の要求は捨てて終わり（今と同じ）。戻らなければ保存（技の要求・区切りの取り直し）。
- 保存の係が無い戦闘（`rewind_save(` を使う技が無い）では 2 は今と同じく通らない。印・封印・体力は 1-4・1-5 で動く。

### 2.2 1回の Lua の要求を適用する順番
今の順（`effect`→状態→経験値→保存）に足す：
1. `apply_status`/`remove_status`（既存）
2. `status_apply`/`status_remove`（既存）
3. **`unit_damage`/`unit_heal`（書いた順）**。撃破は §1.5 の行で経験値に回す。
4. `exp_*`（既存）
5. **`skill_seal`/`skill_unseal`（書いた順）**。表を変え、`set_unit_skill_sealed` を呼ぶ。
6. **`timer_set`/`timer_set_after`/`timer_clear`（書いた順）**
7. `rewind_save`（既存。使い手と持ち主を渡す）
- 戻では 5・6 だけを戻った後に適用（§1.2）。

### 2.3 戻るもの・戻らないもの（BATTLE-REWIND §3.2 に足す分）

| 状態 | 扱い | 理由 |
|---|---|---|
| 時限の印の表 | **戻らない** | 「前の時間で倒れた時刻」に爆発させるため。戻る前に付けた印は戻った後も残る |
| 封印の表 | **戻らない**（復元の後に C++ へ入れ直す） | 戻で外した・付けた結果を戻った後に残すため。§9 の相談3 |
| `unit_damage`/`unit_heal` の結果（体力・撃破・経験値） | **戻る**（C++ と経験値と一緒に） | 戦場の出来事なので、ほかのダメージと同じ |
| 使い手の「もう戻った」印 | 戻らない（今と同じ） | 1戦闘1回 |

## 3. 途中保存（ファイル）
- 巻き戻しの保存は今までどおりファイルに入れない。
- 印と封印は入れる（消えると、再開した後に爆弾が爆発しない・封印が外れるため）。
- `capture_checkpoint()` の payload に、**あるときだけ**次を足し、`version` を **8** にする（`CHECKPOINT_VERSION := 8`。今の「使うときだけ版を上げる」と同じ。版8は版6・7の欄を持てる）：
  ```gdscript
  payload.timers = [{"unit": int, "name": String, "at": int, "source": int, "skill": String, "type": int, "seq": int}, ...]  # seq の順
  payload.timer_seq = int          # 次に使う通し番号
  payload.skill_seals = PackedInt32Array([...])   # 小さい順
  ```
- 読み込みの検査（違えば既存の `_checkpoint_error` で拒否）：版が8でないのに欄がある／件数 256 超え／`unit`・`source` が範囲外／`name` が 1〜64 バイトでない／`at` が 1 未満か 2000000000 超え（保存時の刻み以下は許す。1刻み64件の打ち切りや勝敗の刻みで、過ぎた印が残るため。読み込み後の次の刻みで動く）／`skill` が今の戦闘の型にない／`type` が整数でない・`0 <= type < 型の数` でない・`type_ids[type] != skill`（#1489。`type` の無い行は版8の初めの保存として `type_ids.find(skill)` で補って読む）／`seq` が重なる・`timer_seq` 以上／封印の番号が範囲外・重なる。
- 読み込んだら封印を C++ へ全部入れ直す（`_finish_checkpoint_restore` の中、`_pull()` の前）。検査用の候補（`candidate._restore_checkpoint_state`）でも同じ順。
- 印も封印も無い戦闘は今の版（5〜7）のまま。今の照合値の試験は変わらない。
- `strategy/active_battle_save.gd`・`bridge.gd` は版の数を見ていないことを段階 B で grep して確かめ、見ていれば PR に書く（直すのは版の上限の1か所だけ）。

## 4. 誤りの扱い（共通）
- 引数の型・範囲の誤り：Lua をエラーで止める（その回の要求は全部捨てる）。本文ごとに1回 `push_warning`（既存の `_skill_hit_problems` と同じ）。戦闘は止まらない。
- 適用時に対象がいない（倒れた・範囲外）：黙って捨てる（Lua を書いた時には分からないため）。
- 戻の誤り：§1.2（巻き戻しは行う）。印の Lua の誤り：その印は外れたまま（もう一度は動かない）。

## 5. 技のデータ（作品の JSON）
`battle_skills` の1件に、命中時の Lua と同じ形で2つの欄を足す（どちらも省略可）：
```json
"rewind_lua": "Lua の本文",
"timer_lua": "Lua の本文"
```
- `CombatSkill.valid()`：`supports_hit_lua(kind)` の技だけ。文字・空白だけでない・64KiB 以下。違えば技が無効（`on_hit_lua` と同じ）。
- 型への写し：`on_hit_lua` と同じ所で写す。`_setup_skill_hit_lua()` で `rewind_lua` はチャンネル 96、`timer_lua` はチャンネル 97 として `_register_skill_hit_program` に登録する（命中の今のチャンネルと重ならない番号。`timer_lua` は段階 B、`rewind_lua` は段階 C で、今の最大の番号（`_child_lua_channel`・`_field_option_lua_channel`・`64 + chain_slot` の上限）を確かめて決め、PR に書く）。組み立ての誤りの文の頭は「戻る直前のLua」「印のLua」。
- 同じ VM（`skill_hit_lua.gd`）を使う。`evaluate_skill_hit` に「場所」（`"hit"`・`"buff"`・`"rewind"`・`"timer"`）と、戻・印の値（`rewind_*`・`timer_*`）を渡す引数を足す。今の呼び方（引数を省略）は今と同じ動き。

## 6. 見本：時戻しの爆弾（`data/strategy/b04_skill_sample/scenario.json`）
- 足すのは `battle_skills` に1件、`effect_defs` に2件だけ。**人材（`persons`）には付けない**（今の見本の試験 `check_b04_skill_sample.gd`・`editor_b04_skill_sample.gd` の編成と件数を変えないため）。作者はスキルエディターで好きな人材に付けて試せる。
```json
"effect_defs": {
  "b04_possessed": {"name": "憑りつき", "color": "#b9a7f2", "stack": "refresh", "max_stacks": 1, "duration_sec": 600},
  "b04_bomb_mark": {"name": "爆弾の印", "color": "#f28c6b", "stack": "refresh", "max_stacks": 1, "duration_sec": 120}
},
"battle_skills": {
  "b04_rewind_bomb": {
    "name": "時戻しの爆弾",
    "kind": "ally_buff",
    "reach": 6,
    "cooldown": 2,
    "status": "b04_possessed",
    "target": {"side": "ally", "shape": "circle", "radius": 6, "include_self": false, "pick": "random", "count": 1},
    "on_hit_lua": "-- 選ばれた味方1人に憑りつく。憑りついている間、自分の技は封じる\nlocal me, ally = hit_attacker(), hit_target()\nif rewind_save(ally) then\n    skill_seal(me)\nend",
    "rewind_lua": "-- 憑りついた味方が倒れた：まわりの敵に爆弾を仕掛けてから時を戻す\nlocal fallen = rewind_holder()\nlocal foes = select_units{base = \"unit\", base_unit = fallen, shape = \"circle\", radius = 4, side = \"enemy\", count = 8}\nfor _, foe in ipairs(foes) do\n    timer_set(foe, \"show\", rewind_to_tick() + 1)\n    timer_set(foe, \"boom\", rewind_fallen_tick())\nend\nskill_unseal(rewind_caster())",
    "timer_lua": "-- 印の時刻が来た\nlocal foe = timer_unit()\nif timer_name() == \"show\" then\n    status_apply(foe, \"b04_bomb_mark\")\nelseif timer_name() == \"boom\" then\n    status_remove(foe, \"b04_bomb_mark\")\n    unit_damage(foe, 120)\nend"
  }
}
```
- 流れ：補助の技で味方1人（ランダム）に憑りつき（保存の持ち主＝その味方、使い手＝自分）→ 自分を封じる → 味方が倒れる → 戻の中でまわりの敵に印を2つ（すぐ見せる印・倒れた時刻の印）、封印を外す → 時が戻る → 次の刻みに「爆弾の印」の状態が見える → 前に倒れた時刻に 120 のダメージ。使い手はもう戻ったので、その後に技を使っても `rewind_save` は false（憑りつきの状態だけかかる）。
- `"show"` の印を使う理由：状態（`status_apply`）は巻き戻しで消える要求なので、戻の中では使えない。戻った直後に印の Lua で付ける（§1.2 の決まりの使い方の例）。
- 作者向けの一覧（`scripts/strategy/lua_author_reference.gd`）：
  - `CONTEXTS` に `"rewind": "戻る直前"`・`"timer": "時限の印"` を足す。
  - `EXAMPLES` に足す（1関数1行、短い説明＋貼り付けて使える例）：`rewind_save(u)`（今の行の説明を「持ち主と使い手」に直す）・`rewind_holder()`・`rewind_caster()`・`rewind_fallen_tick()`・`rewind_to_tick()`・`timer_set`・`timer_set_after`・`timer_clear`・`timer_left`・`timer_now`・`timer_unit()`/`timer_source()`/`timer_name()`・`skill_seal`/`skill_unseal`・`skill_sealed`・`unit_damage`・`unit_heal`・`select_units` の `base = "unit"`。最後に「組み合わせの例：時戻しの爆弾」として §6 の3本の Lua を1件ずつ（場所 hit・rewind・timer）。
  - 「巻き戻しで消える要求は戻る直前の Lua では使われない」ことを `rewind_holder()` の説明に書く。

## 7. 段階（1 Issue・1 PR ずつ）と触るファイル

| 段階 | 目的 | 作業ブランチ（例） | 触るファイル（scope） | 依存 | 担当の目安 |
|---|---|---|---|---|---|
| A C++ の最小の追加 | `Unit::skill_sealed`＋`permits` の先頭の1行、`adjust_hp`、2つのバインド | `claude/rewind-parts-a-native` | `native/core/battle_core.h`・`battle_core.cpp`・`native/godot/battle_native.h`・`battle_native.cpp`・`native/core_tests/`（試験1本の追加）・`bin/` の作り直したライブラリ | なし | architect（戦闘の計算のため）。作り直しと照合は build-and-test.md。作者の Windows 起動確認 |
| B 時限の印 | §1.3・`timer_lua`・§2.1 の 1-5・§3 の印 | `claude/rewind-parts-b-timer` | `scripts/battle_timers.gd`（新規。`battle_rewind.gd` と同じ形の係）・`scripts/battle_sim.gd`・`scripts/skill_hit_lua.gd`・`scripts/combat_skill.gd`（`timer_lua` の検査と写し）・`tests/check_battle_timers.gd`（新規） | なし（A と並べてよい：ファイルが分かれている） | implementer |
| C 持ち主と使い手・戻る直前の Lua | §1.1・§1.2・§1.6・§1.7・§2.1 の 2 | `claude/rewind-parts-c-holder` | `scripts/battle_rewind.gd`・`scripts/battle_sim.gd`・`scripts/skill_hit_lua.gd`・`scripts/combat_skill.gd`（`rewind_lua`）・`tests/check_battle_rewind.gd`・`tests/check_battle_rewind_lua.gd`（項目の追加と、使い手で数える形への直し） | B の取り込み後（同じファイル） | implementer（巻き戻しの順番は architect が確認） |
| D 封印と Lua の体力 | §1.4・§1.5・§2.2 の 3・5・§3 の封印 | `claude/rewind-parts-d-seal-hp` | `scripts/battle_sim.gd`・`scripts/skill_hit_lua.gd`・`scripts/battle_growth.gd`（`read_events` に `HIT_SCRIPT` の行を通すのに直しが要るときだけ）・`tests/check_battle_skill_seal.gd`（新規）・`tests/check_lua_unit_hp.gd`（新規） | A と C の取り込み後 | implementer |
| E1 見本と一覧 | §6 の見本・一覧・作者の流れの試験 | `claude/rewind-parts-e1-sample` | `data/strategy/b04_skill_sample/scenario.json`（§6 の3件だけ）・`scripts/strategy/lua_author_reference.gd`・`tests/check_rewind_bomb_sample.gd`（新規）・`tests/editor_lua_author_reference.gd`（件数の更新だけ） | D の取り込み後 | implementer（定型の一覧は lightweight-worker でもよい） |
| E2 スキルエディターのボタン | 「戻る直前のLua」「印のLua」の2つのボタン | `claude/rewind-parts-e2-editor` | `scripts/strategy/combat_skill_editor.gd`（`_add_buff_lua_button` と命中時の Lua の欄の後に2行ずつ。本文の画面は `_open_hit_lua` と同じものを見出しと欄名を変えて使う）・`tests/editor_skill_hit_lua.gd`（ボタンの項目の追加） | C の取り込み後（E1 と並べてよい：ファイルが分かれている） | implementer |

- 各 PR は reviewer の独立レビューの後、作者または指名された取り込み担当が取り込む。Issue 番号は作成時に #228 と #1468 に記録する。
- A の dll が無い環境（古いライブラリ）では、`has_method("set_unit_skill_sealed")`・`has_method("adjust_unit_hp")` が false。そのとき `skill_seal`・`unit_damage` などの要求は捨て、1戦闘1回 `push_warning("この戦闘ライブラリでは技の封印／Lua の体力の変更を使えません。")`（今の `remove_effect` が無いときと同じ扱い）。

## 8. 合格試験

### A（`native/core_tests/`、C++ だけ）
1. 封じた人は通常の攻撃・回復・補助・台本の予約・倒れたときの技のどれも出さない。外すと次の刻みから出す。ほかの人は変わらない。
2. `capture`→`restore` で `skill_sealed` は入らず、チェックポイントのバイト列は封印の有無で変わらない。VERSION は 29 のまま。
3. `adjust_hp`：減らす・増やす（最大で止まる）・0 で倒れる（`EV_DEATH` が1つ、隊長の交代・召喚の数が刻みの中で倒れたときと同じ）・倒れた人・範囲外・勝敗の後は 0。
4. 既存の core_tests と照合値が変わらない。

### B（`tests/check_battle_timers.gd`、headless）
1. `timer_set_after(hit_target(), "fuse", 1)` を命中時に付けると、30刻み後の刻みに `timer_lua` が1回だけ動き、`timer_unit()`・`timer_source()`・`timer_name()`・`hit_attacker()`・`hit_target()` が §1.0 の値。
2. 同じ刻みの印は `at`→`seq` の順。1刻み64件を超えた分は次の刻み。同じ `(u, name)` は上書き。`timer_clear` で動かない。`timer_left` の値。
3. 範囲外の刻み・名前・秒はエラー（戦闘は止まらず警告は1回）。257件目は捨てて警告1回。
4. 印の時刻に対象が倒れていれば動かない。付けた人が倒れていても動く。
5. 勝敗が決まった刻みでは動かない。`timer_lua` が無い技の印は外れるだけ。
6. 印の Lua の中の `timer_set` は早くても次の刻み。
7. 途中保存：印のある戦闘は版8で、読み込むと同じ C++ の刻みに1回だけ動く。印の無い戦闘は今の版のまま。壊れた欄（範囲外・重なり・範囲外の `at`・知らない技）は拒否。
8. 印が無い戦闘は C++ の呼び出しの回数・照合値が今と同じ（`check_strategy` の `9d4e0516a15f36f1`）。

### C（`tests/check_battle_rewind.gd`・`check_battle_rewind_lua.gd` に追加）
1. `rewind_save(ally)`：持ち主が倒れたら1回戻る。使い手が倒れても戻らず、保存は残る。持ち主が撤退したら捨てる。
2. 使い手で数える：戻った使い手は、別の持ち主でも二度と保存できない。同じ使い手が別の人に保存し直すと前の保存は消える。`rewind_save()`（引数なし）の今の試験はそのまま通る。
3. 別の陣営・建物・倒れた人・範囲外は false。戻の中は false。
4. 戻る直前の Lua：戻る前の状態（持ち主は倒れている）で動き、`rewind_holder()`・`rewind_caster()`・`rewind_fallen_tick()`（倒れた刻みの C++ の刻み）・`rewind_to_tick()`（保存の刻み）が正しい。
5. 戻の中の `timer_set`（下限が `rewind_to_tick()`）は戻った後に残り、`rewind_fallen_tick()` の印は戻った後にその刻みへ来たとき動く。`status_apply`・`exp_add` は捨てられ警告が1回。
6. 戻の Lua がエラーでも巻き戻しは行い、要求は全部捨てる。復元に失敗したら戻の要求は適用されない。
7. 勝敗が決まった刻み・区切りと同じ刻みでは戻の Lua は動かない。
8. `select_units{base = "unit", base_unit = 倒れた人, ...}`：倒れた人の場所を中心に、その人から見た敵を選ぶ。`base_unit` の欠け・範囲外・ほかの base での指定はエラー。
9. 区切りの後の取り直しは同じ持ち主で行い、持ち主が倒れていれば取り直さない。

### D（`tests/check_battle_skill_seal.gd`・`check_lua_unit_hp.gd`）
1. `skill_seal(u)` の人は攻撃・補助・回復を出さず、`skill_unseal` で戻る。`skill_sealed` の値。
2. 封印は巻き戻しで戻らない（保存の後に封じても、戻った後も封じたまま。戻で外せば外れたまま）。途中保存に入り（版8）、読み込むと C++ にも入る。
3. `unit_damage`：固定の量、0 で倒れ、当てた人に命中と撃破の経験値（普通の命中と同じ量）、同じ陣営なら経験値なし、召喚物の撃破は呼んだ本人。同じ刻みの後の命中の Lua はその人を倒れたとして扱う。
4. `unit_heal`：最大で止まる、倒れた人は生き返らない。
5. 持ち主を `unit_damage` で倒すと、同じ刻みの最後に巻き戻る。
6. 範囲外の量はエラー、65件目の要求はエラー。A のライブラリが無いときは捨てて警告1回。

### E1（`tests/check_rewind_bomb_sample.gd`、headless）**作者の技の流れを1本通す試験**
見本の作品の `b04_rewind_bomb` を使う隊長1人＋味方2人＋敵4人の小さな戦場（データは試験の中で作る。見本の人材は変えない）：
1. 技を使うと味方の1人に `b04_possessed` がかかり、保存の持ち主はその味方・使い手は隊長、隊長は封じられる（以後、技を出さない）。
2. その味方が刻み F に倒れる → 同じ刻みの最後に戻の Lua が動き、まわりの敵（半径4）に印が2つずつ付き、時が保存の刻み S へ戻る。味方は生き返り、隊長の封印は外れている。
3. S+1 の刻みに敵へ `b04_bomb_mark` がかかる（画面で見える状態）。
4. C++ の刻みが F に来たとき、印の付いた敵それぞれに 120 のダメージ（`unit_damage`）。倒した敵の撃破の経験値は隊長に入る。印は残っていない。
5. その後、隊長が技を使っても `rewind_save` は false（1戦闘1回）で、封印もされない。味方がもう一度倒れても戻らない。
6. 同じ流れを途中保存（F より前）から再開しても、F で同じ敵に1回だけ爆発する。
7. 作者向けの一覧に §6 の関数と組み合わせの例が載り、例の本文が組み立てられる（`editor_lua_author_reference.gd`）。

### E2（`tests/editor_skill_hit_lua.gd` に追加）
1. 命中する技・補助の技の画面に「戻る直前のLua」「印のLua」のボタンがあり、書いて保存すると技に `rewind_lua`・`timer_lua` が入り、消すと欄が消える。ほかの技の種類には出ない。

### 全段階の回帰
`check_battle_rewind`・`check_battle_rewind_lua`・`render_battle_rewind`・`check_battle_objectives_2`・`check_ally_buff_skill`・`check_skill_hit_lua`・`check_extended_skill_hit_lua`・`check_target_select_lua`・`check_growth_lua`・`check_b04_skill_sample`・`editor_b04_skill_sample`・`editor_lua_author_reference`・`check_battle_checkpoint`・`check_strategy`（照合値 `9d4e0516a15f36f1` が変わらない）。結果は成功/失敗の数と、失敗の抜粋だけを PR に書く。

## 8.1 今回作らないもの
- 印・爆発の専用の絵や音、ダメージの数字の表示（状態の色で見せる）。
- `rewind_lua`・`timer_lua` を技以外（ギミック・イベント）から使うこと。
- 封印する技の種類の選び分け（攻撃だけ・補助だけ）。必要なら後で `skill_seal(u, 種類)` の形で足せる。
- 時間で切れる封印（印と組み合わせれば作れる）。

## 8.2 おすすめで決めた点（作者は後で見直せる）
1. **戻の中の「消える要求」はエラーにせず捨てて警告**。エラーで止めると印まで消えてしまうため。
2. **印の時刻は C++ の刻み**（巻き戻しで戻る時計）。「前の時間で倒れた時刻」に合わせるため。
3. **印は付けた人が倒れても動き、付けられた人が倒れていれば動かない**。
4. **持ち主は使い手と同じ陣営だけ**。敵に結びつけると、プレイヤーが敵を倒すたびに時間が戻る抜け道になるため。後で外せる。
5. **Lua のダメージは守り・耐性を無視した固定の量**。守りを入れたいときは `unit_*` で読んで計算できる。
6. **見本は人材に付けない**。今の見本の試験を変えないため。

## 9. 作者に相談したい点（おすすめ付き。おすすめ案で書いてある）
1. **時限の印が動いたときの中身**
   - 案1（おすすめ）：**技の「印の Lua」を動かす**。爆発のダメージだけでなく、回復・状態・次の印・封印の解除など何にでも使えて、作者の「汎用の部品を組み合わせる」方針に合う。名前で分けられるので1つの技で何種類も印を使える。
   - 案2：`timer_set(u, 刻み, 名前, ダメージ量)` のように**ダメージを固定で入れる**。Lua を1本減らせるが、爆発以外（見せる印・時間で切れる封印など）に使えない。
2. **C++ の最小の追加（技の封印と Lua の体力）**
   - 調べた結果、技の封印も Lua からのダメージも、今の C++ の機能だけではできない（§1.4・§1.5）。
   - 案1（おすすめ）：**C++ に2つだけ足す**（ユニットの「封印」の印1つと、体力を変える関数1つ。保存の形は変えない）。dll の作り直しと、作者の Windows での起動確認が1回要る。
   - 案2：C++ を変えない。封印は「攻撃間隔を大きくする状態」で近いことをする（次の1回は出てしまう）、ダメージは周期の状態で少しずつ入れる（一度に大ダメージは出せない）。
3. **封印と印を、巻き戻しで戻すかどうか**
   - 案1（おすすめ）：**戻さない**（時間が戻っても残る）。戻る直前の Lua で外した封印・付けた印が、そのまま戻った後に効く。決まりが「印と封印は時間の外にある」の1つで済む。
   - 案2：封印だけ戻す（C++ の保存に入れる。保存の版が 29→30 に上がる）。戻った後の封印は「保存した時」の状態になり、戻る直前の Lua で外したいときは印を使って戻った後に外す。
