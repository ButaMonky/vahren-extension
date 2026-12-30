# 戦闘のプログラムの地図

戦闘・技・CPU の判断を**後から作り変える・付け足す**ときに、どこを見ればよいかをまとめた案内です（#2023）。
対象は現在の本体 `prototypes/09_strategy/`。ファイルの場所はこのフォルダーからの相対で書きます。
原作に合わせて足した決め事（あとで変えてよいもの）と、その変え方の一覧は [classic-adjustable-rules.md](classic-adjustable-rules.md) にあります。

> 言葉の説明
> - **刻み**：戦闘の時間の1コマ。1秒は `rules.tick_rate` 刻み（既定 30）。戦闘は「1刻みずつ全員を少し動かす」をくり返して進む。
> - **C++**：速く動くプログラムの言葉。戦闘の重い計算はここ。変えたら組み直し（ビルド）が要る。
> - **GDScript**：Godot の言葉。データの読み込み・画面・Lua の呼び出しなど。組み直しは要らない。
> - **照合値**：戦闘を最後まで回した結果をまとめた数字。計算を変えていないことの確かめに使う。
> - **入口**：その部品を呼び出す最初の関数。作り変えるときはまずここを読む。

## 1. 全体の形

```
 作品のデータ（JSON・Lua）
        │ 読み込み・名前の読み替え・検査（GDScript）
        ▼
 scripts/battle_sim.gd ── 戦闘の窓口。データを C++ へ渡し、命令を伝え、結果を配列で受け取る。
        │                Lua（命中・合図・対象選び・効果の周期）・召喚・勝ち条件・成長・巻き戻しもここから呼ぶ。
        ▼
 native/godot/battle_native*.cpp ── C++ と Godot のつなぎ役（値の変換だけ。計算はしない）
        ▼
 native/core/battle_*.cpp ── 戦闘の計算そのもの（Godot に頼らない普通の C++）
        ▼
 scripts/battle_view.gd ほか ── 表示（計算の結果を読んで描くだけ）
```

計算と表示は分けてあります。計算は画面なしで動き、試験もそれで回します。

## 2. C++ の戦闘の計算（`native/core/`）

| ファイル | 中身 | 入口 |
|---|---|---|
| `battle_core.h` | 型の定義（ユニット・部隊・兵種・弾・効果・規則）。すべてのファイルが読む | — |
| `battle_core.cpp` | 全体の流れ：乱数・準備・命令・**1刻みの順番**・勝ち負け・照合値 | `Battle::step` |
| `battle_squad_ai.cpp` | 部隊の作戦の流れ（付いて行く・つないだ範囲 → CPU の思考の型に聞く → 命令に沿って道を引く）、隊長の交代、退く | `update_squad` |
| `battle_tactics.h`・`battle_tactics*.cpp` | **CPU の思考の型**（部隊の作戦・兵の狙い・兵の歩き方）。`_ex`＝今の Ex の動き、`_classic`＝原作の動き。部隊の move_style で選ぶ | `Battle::tactics` |
| `battle_move_style.cpp` | 原作の動き（classic）の細かい計算 | `update_squad_classic` |
| `battle_army_tactics.cpp` | 原作の**軍の作戦**（陣営ごとに CPU の部隊が狙う敵の部隊を決める。作戦 0〜3）。`rules.vt.army_tactics` で入れる | `update_army_tactics` |
| `battle_unit.cpp` | 1体の行動（近くの敵を探す・攻撃を始める・技の予約・歩き方の選び分け） | `update_unit` |
| `battle_movement.cpp` | 歩く・押し合い | `move_to`・`separate` |
| `battle_shots.cpp` | 飛び道具（弾・ビーム・貫通・跳ね返り・連鎖・範囲・地面の効果） | `launch_projectile`・`advance_*` |
| `battle_under.cpp` | 橋の上と下の足場（下を通れる橋、#49）。下を通れるマスだけに「下の面」を持たせ、ユニットの lv（0 ふつう・1 橋の上・2 橋の下）を決める。橋の上と下は直接つながず、押し合い・近接の攻撃もしない。橋が壊れたときの落ち方。下の面の区域の番号（下の面でつながる区域は同じ番号）。立つ面が隊長と違う兵が隊長の面まで歩く道（Ex）。決まりはファイルの頭 | `set_under_grid`・`step_layer`・`build_under`・`build_under_regions`・`follow_leader_face`・`resolve_under_falls` |
| `battle_shot_block.cpp` | 物が弾を止める（blocks_shots）・物の後ろの兵を守る（cover）。マスごとの値を読むだけ。橋の下の兵は地面の高さから撃ち、橋の上と下の間は橋の板が止める（#49。貫通・跳ね返りの弾は撃った時の高さと面を持つ）。CPU の遠くへ撃つ兵（複数の技・原作式の技の兵も）が狙いを決めるときに線を1本見る（止まるなら線の通る敵へ）。原作式の弾も1コマに動いた線で止まる（classic_core.cpp から ClassicWorld の launched・shot_stopped で呼ぶ）。止められた弾は止めたマスの体力のある物（耐久物）に当たり、爆発する弾は止まった所で爆発する（Ex の山なりの範囲の弾・追いかける弾の当たりの処理、原作式は ClassicRunner::stop_hit で当たりの道）。爆風（範囲の当たり・巻き込み・原作式の爆発や投げる弾の当たり・物の爆発。まっすぐ飛ぶ矢は除く）は中心から相手への線が物・橋の板に遮られたら当たらない（橋の上と下も分ける）。壊れた後も弾を止める瓦礫は、定義の broken の rubble_hp があれば止めた弾で削れ、0 で弾を通す。CPU の遠くへ撃つ兵は、線を止めるのが削れる瓦礫だけなら、線の通る敵の次に狙って瓦礫を削る（aim_line_state）。CPU のふつうの弓は、瓦礫越しの敵が届かない・敵を選べないとき、敵への線をふさぐ届く所の瓦礫そのものを撃ちながら進む（rubble_target・shoot_rubble）。景観物への物の爆発も壁を越えない（blast_reaches_point、scenery.gd）。決まりはファイルの頭（#3117・#3118） | `set_shot_grid`・`set_shot_owners`・`shot_block_distance`・`shot_block_units`・`shot_struck`・`hit_stopping_object`・`blast_reaches`・`blast_reaches_point`・`set_rubble`・`wear_rubble`・`aim_lines`・`aim_line_state`・`rubble_target`・`shoot_rubble`・`shot_cover_factor`・`classic_shot_stopped` |
| `battle_combat.h`・`battle_combat*.cpp` | **能力の計算の型**（ステータスとダメージの式）。`_ex`＝今の Ex 式、`_vt`＝原作式。本体は型に「ダメージは？」「行動の回か？」と聞く | `Battle::combat` |
| `battle_damage.cpp` | 攻撃の当たり（`attack`）、原作式の能力の細かい計算（vt_*）、倒れる | `attack`・`vt_damage_of` |
| `battle_effects.cpp` | 効果（毒・速さ上げなど時間で消える状態） | `apply_effect`・`update_effects` |
| `battle_support.cpp` | 回復・補助の技、**対象選び** | `select_targets` |
| `battle_summon.cpp` | 召喚 | `summon_units`・`resolve_summon_waves` |
| `battle_classic.cpp` | 原作式の技の戦闘側のつなぎ | `cast_classic` |
| `classic_core.cpp/.h` | 原作式の技の弾の動き（弾の係 ClassicRunner） | — |
| `battle_terrain.cpp` | 歩けるマス・歩いて行ける範囲・地形の変化・危ない場所 | `build_edges`・`apply_hazards` |
| `battle_pathfind.cpp` | 道探し（A*） | `find_path_mt` |
| `battle_checkpoint.cpp` | 途中保存・巻き戻し用の写し | — |
| `battle_internal.h` | 上のファイルどうしで使う小さな共通部品 | — |

各ファイルの頭に、役割・入口・足し方の説明があります。

### 1刻みの順番（`Battle::step`）

0. 下を通れる橋（#49）が壊れていたら、橋の上の兵を落とす（`resolve_under_falls`。下を通れる橋の無い地図では何もしない）
1. 近くの敵を探す升目を作り直す（`build_grid`。下を通れる橋のある地図では、ここで橋の上か下か＝lv も決め直す）
   - 軍の作戦（`rules.vt.army_tactics` のとき、`update_army_tactics`）：陣営ごとに CPU の部隊の狙いを決める
2. **部隊ごとに作戦を決める**（`update_squad` → CPU の思考の型に聞く）
3. **1体ずつ行動**（番号の順。狙う・攻撃を始める・歩く）
4. 押し合い → 危ない場所 → 状態異常（vt）→ 効果の時間を進める（効果の Lua はここ）
5. 飛び道具・技を進める（決まった一撃 → 追いかける弾 → 貫通 → ビーム → 跳ね返り → 連鎖 → 原作式の弾 → 押し出し → 範囲 → 放物線 → 地面 → 回復 → 補助）
6. 勝ち負けの判定 → 決まっていなければ召喚

GDScript 側（`battle_sim.gd` の `step`）は、この C++ の1刻みの前後で、戦闘のイベント待ち・攻城の作戦（`siege.step`）・召喚物の時間切れ・勝ち条件・命中の Lua・合図・成長の数え上げを行います。

## 2.5 つなぎ役（`native/godot/`）

GDScript から C++ の戦闘を呼ぶための窓口です。値の形を変えて渡すだけで、計算はしません。

| ファイル | 中身 |
|---|---|
| `battle_native.h` | GDScript から呼べる関数の宣言 |
| `battle_native.cpp` | 呼べる関数の一覧（`_bind_methods`）・準備・1刻み（Lua の呼び出しつき）・命令・照合値・途中保存 |
| `battle_native_terrain.cpp` | 地図・地形・効果範囲・危ない場所・戦闘中の地形の変化 |
| `battle_native_types.cpp` | 兵種のデータ（能力・攻撃の技・当たったときの効果・原作式の能力 vt）と規則を渡す。**兵種の欄を足すときは `add_unit_type`** |
| `battle_native_skills.cpp` | 効果の定義・対象選び・召喚・HP の増減 |
| `battle_native_classic.cpp` | 原作式の技（技の欄 → C++ の部品は `classic_part_from`） |
| `battle_native_read.cpp` | 表示のために状態を読み出す（`get_*`） |

新しい関数を GDScript から呼べるようにする手順：`battle_native.h` に宣言 → 役割の合うファイルに本体 → `battle_native.cpp` の `_bind_methods` に1行。

## 3. GDScript の部品（`scripts/`）

| ファイル | 中身 |
|---|---|
| `battle_sim.gd` | 戦闘の窓口（データを C++ へ渡す・Lua を呼ぶ・結果を受け取る） |
| `classic_skill.gd` | **原作式の技の部品**：保存の形・欄の表 FIELDS（エディター・検査・Lua 書き出しが共用） |
| `classic_status.gd` | 原作式の能力を上げる技（func status） |
| `combat_skill.gd` | Ex 式の技（制作画面で作る技）の形と読み込み |
| `battle_unit_skills.gd` | 戦闘中の技の付け替え・常に効く技の付け外し |
| `move_styles.gd` | **動き方の型の表**（"ex"・"classic"）と、部隊ごとにどれを使うかの決め方 |
| `siege_ai.gd` | **攻城の CPU の判断**（敵に歩いて行けないとき、城門を壊す・城壁を壊す・待つに点数を付けて選ぶ。重みは `data/battle/siege_ai.json`） |
| `strategy/core.gd` の `cpu_next`・`cpu_exec` | **戦略マップの CPU の判断**（雇う・攻める・内政など。1回に1つの行動を返す） |
| `battle_hooks.gd` | 合図（「倒れた」「攻撃を受けた」などで Lua を動かす） |
| `battle_ai_script.gd` | **戦闘の AI の台本**（軍ごとの Lua のファイルで、組み込みの作戦に上乗せして部隊を動かす。戦闘データの `ai_scripts`。仕様 `docs/codex/tasks/BATTLE-AI-SCRIPT.md`、#2438） |
| `skill_hit_lua.gd`・`skill_cast_lua.gd`・`target_pick_lua.gd`・`effect_period_lua.gd` | 技の Lua（命中したとき・使う直前・対象選び・効果の周期） |
| `battle_summons.gd` | 召喚の係（兵種・強さ・陣営・つなぐ・消す） |
| `effect_data.gd` | 効果・地形のデータをそろえる |
| `unit_stats.gd`・`growth.gd`・`battle_growth.gd` | 能力の名前の読み替え・成長・経験値 |
| `battle_objectives.gd` | 勝ち条件 |
| `object_under.gd` | 物の定義の under（下のすき間 clearance）から、橋の下の面（高さ・動き方ごとの入れるか・重さ・速さ）を作って C++ へ送る（準備・マスが変わったとき・地図の切り替え。#49）。under の無い地図は何も送らない |
| `object_shots.gd` | 物の blocks_shots・cover から、弾を止める高さ・遮蔽のマスの値を作って C++ へ送る（準備・マスが変わったとき・地図の切り替え。#3117・#3118）。止められた弾が当たる耐久物のマス（owners）も、耐久物の番号が決まった後に送る。瓦礫の体力（broken の rubble_hp・armor、`rubble_of`）を読み、削れきった物（rubble_cleared）は止めない（印を付けるのは structures.gd） |
| `battle_rewind.gd` | 巻き戻し |

### `battle_sim.gd` の中の節

`battle_sim.gd` は大きい（約7000行）ですが、GDScript は1つの部品（クラス）を複数のファイルに分けられないので、節（`# ----` の見出し）で区切っています。
すでに独り立ちできる係は別ファイルにしてあります（召喚 `battle_summons.gd`・合図 `battle_hooks.gd`・巻き戻し `battle_rewind.gd`・時限の印 `battle_timers.gd`・技の付け替え `battle_unit_skills.gd`・勝ち条件 `battle_objectives.gd`）。
新しい係を足すときも、`battle_sim.gd` に直接書き足さず、同じように別ファイルの係を作って `battle_sim.gd` から呼ぶ形にします。

| 節（見出しまたは関数） | 中身 |
|---|---|
| （頭〜）`setup`・`_setup_rest` | データを読んで C++ へ渡す（兵種・部隊・地図・効果） |
| 効果（D-01） | 効果・地形の効果の登録 |
| 動き方（D-01 の 3 章） | 動き方の種類（歩く・飛ぶ・泳ぐ）と兵種の登録 |
| 戦闘の途中で型を足す・人材を呼ぶ | 召喚・変身で戦闘中に兵種を足す |
| `step`・`_step_battle` | 1刻みの GDScript 側（イベント待ち・攻城・召喚・勝ち条件・命中の Lua・合図・成長） |
| 合図・戦闘のイベントの入口・様子の合図 | 起きた時に Lua を動かす（BATTLE-HOOKS.md） |
| 補助の技と対象選び | 回復・補助の技、Lua からの対象選び |
| マップの切り替え | 戦闘中の地図の差し替え |
| 戦闘の巻き戻し・完了した刻みの保存と復元 | 途中保存と巻き戻し |

## 4. 作り変える・付け足すときの入口（差し替え口の一覧）

| したいこと | まず見る所 | 足し方の要点 |
|---|---|---|
| **CPU の思考パターンを足す** | `battle_tactics.h`（差し込み口の一覧と手順）、手本は `battle_tactics_ex.cpp` | `MOVE_STYLE_*` に番号を1つ → 新しいファイルに型（部隊の作戦・兵の狙い・歩き方）を書く → friend と `Battle::tactics()` に1行ずつ → `move_styles.gd` の表に名前。既存の型は変えない |
| 今の Ex の狙い方を変える | `battle_tactics_ex.cpp` | 今は60刻みごとに一番近い敵の部隊。兵は近くの敵（遠くへ撃つ兵は、線が物・橋の板で止まる敵を外す）。新しい型として足すと元の動きを残せる |
| **戦闘の AI をファイルで足す（作品ごとの戦術）** | `battle_ai_script.gd`（仕様 `BATTLE-AI-SCRIPT.md`） | 作品の Lua の台本で足す（エンジンは変えない）。台本から使える部品を増やすなら、技の Lua の部品は `SHARED` に名前を1つ、AI だけの部品は `methods` と `_reader` に1つずつ |
| 攻城の判断を変える | `siege_ai.gd` | 選択肢と点数の重みはデータ。選択肢を足すなら `_choose`（点数付け）と `_apply`（命令にする）に足す |
| 戦略マップの CPU を変える | `strategy/core.gd` の `cpu_next` | 行動の候補を順に調べて1つ返す形 |
| **原作式の技の欄を足す** | `classic_skill.gd` の `FIELDS` → `battle_sim.gd` で C++ へ渡す所 → `classic_core.cpp`／`battle_classic.cpp` | 欄の表に1行足すと、エディター・検査・Lua 書き出しに出る。動きは C++ 側に足す |
| 隊長の型を作り直すときも兵種の技（classic_skills）を持たせる | `scripts/battle_sim.gd` の `_leader_motion_types` | 兵種の欄 classic_skills（#2089） |
| レベルで覚える技（兵種の欄 learn） | `scripts/classic_learn.gd`（技の並びを決める）、`scripts/battle_sim.gd` の `_add_chain`・`_refresh_learned`（覚えた後の型を作る・替える） | 兵種の learn（#2672） |
| 技の mp が負なら MP が増え、最大を超えて貯まる | `native/core/battle_core.h` の `vt_mp_enough`・`vt_spend_mp`・`vt_mp_add_capped` | 技の mp・兵種の skill_mp（#2092） |
| 負の hprec・mprec（行動の回ごとに減り、体力 0 で倒れる） | `native/core/battle_damage.cpp` の `vt_regen` | 兵種の hprec・mprec（#2108） |
| 原作式の技の pair_next・just_next（発射と同時に出す部品）と next_order の rush 順 | `native/core/classic_core.cpp` の `ClassicRunner::cast`・`spawn_part` | 部品の pair_next・just_next・next_order・rush（#2101） |
| 原作式の技の画面の揺れ（shake＝揺れるコマ数・幅 2px） | `scripts/classic_shot_looks.gd` の `Shake`、`scripts/battle_view.gd` の `ClassicShotLayer` | 技の欄 shake（#2096） |
| 原作式の技の画面の揺れの強さ（技ごとの幅・全体の倍率） | `scripts/classic_shot_looks.gd` の `Shake.power`・`configure`、`scripts/battle_view.gd` の `ClassicShotLayer` | 部品の shake_power、決まり・舞台の classic_shake_scale（#2103） |
| 原作式の弾の絵の無い部品・影（舞台で切り替え）と image = @@ | `scripts/classic_shot_looks.gd` の `configure`・`style`、`scripts/battle_view.gd` の `_caster_texture` | 決まり・舞台の classic_shot_blank・classic_shot_shadow（#2099） |
| 原作式の d360 の絵の向き（上向きの絵を進む向きへ） | `scripts/classic_shot_looks.gd` の `angle` | 部品の d360・d360_adj・wave_rotate（#2105） |
| Ex 式の技の種類（弾の種類）を足す | `battle_shots.cpp` | 弾の入れ物と `advance_xxx` を足し、`step` の⑤に「あれば動かす」を1行 |
| **ステータス・ダメージの式を変える／新しい能力の型を足す** | `battle_combat.h`（差し込み口の一覧と手順） | 新しいファイルに型を書く → `battle_core.h` の friend に1行 → `battle_combat.cpp` の `Battle::combat()` で選ぶ。今の Ex 式・原作式は残る |
| **能力（攻撃・防御・魔力・技術など）の読み方を変える／作り直す** | `battle_combat.cpp` の `CombatModel::base_stat`・`CombatModel::stat` | 能力を読む所はすべて `Battle::unit_stat`（→ `CombatModel::stat`）を通る（#2037）。今の値＝兵種の値＋成長の加算（base_stat）＋戦闘中の足し分（`Unit::stat_bonus`）。番号は `UnitStat`（原作の能力の表と同じ並び）。作り直すときはこの2つを上書きすればよい。戦闘中の上げ下げは `Battle::add_stat_bonus`（上限・下限は兵種の `stat_max_pct`） |
| 効果（状態）の種類を足す | データ（`data/effects.json`）。仕組みは `battle_effects.cpp` | ほとんどはデータだけで足せる |
| **新しい状態異常を足す／見た目を付ける** | 効果の定義に `stun`・`silence`・`confuse`・`visual` を書く。見た目の絵は `scripts/status_visual.gd` | 手順は [status-ailments.md](status-ailments.md) |
| 対象選びの形・絞り込みを足す | `battle_support.cpp` の `select_targets` | 仕様 `docs/codex/tasks/BATTLE-TARGET-SELECT.md` |
| 召喚の決まりを変える | `battle_summons.gd`（GDScript）・`battle_summon.cpp` | 仕様 `BATTLE-SUMMON-SKILLS.md` |
| Lua から読める情報を足す | `skill_hit_lua.gd` ほか | 足したら `docs/codex/tasks/LUA-INFO-CATALOG.md` に書く |
| 道の探し方を変える | `battle_pathfind.cpp` の `find_path_mt` | 引数：動き方の種類・出発・行き先（下を通れる橋のある地図では、出発・行き先が橋の下か） |
| 橋の上と下の決まりを変える（#49） | `battle_under.cpp` の頭、GDScript は `object_under.gd` | 下の面は疎（橋のマスだけ）。ふつうのマスの道・歩きは今までの計算のまま。under の無い地図は照合値が変わらないこと |

## 4.5 技の欄を1つ足す手順（原作式の技）

原作式の技は「部品（弾1つぶん）の木」で、部品の欄（`image`・`speed`・`damage` など）を読みます。欄を1つ足すときは、次の順に通します。

1. **欄の表**：`scripts/classic_skill.gd` の `FIELDS` に1行（名前・種類・既定値・説明・まとまり）。これだけで、技のエディター・検査・「Lua で書くと」に出ます。
2. **C++ へ渡す形**：同じファイルの `native_part`（部品の辞書 → C++ へ渡す辞書）で値を入れる。
3. **つなぎ役**：`native/godot/battle_native_classic.cpp` の `classic_part_from` で辞書から読む。
4. **部品の型**：`native/core/classic_core.h` の `ClassicPart` に欄を足す（既定値は「今までと同じ動き」になる値にする）。
5. **動き**：弾の動きなら `classic_core.cpp`（弾の係 ClassicRunner）、戦闘とのやりとり（当たり・回復・召喚・突撃）なら `battle_classic.cpp`。
6. **見た目**だけの欄なら 3〜5 は要らず、`scripts/classic_shot_looks.gd` で描き方を足す。
7. **試験**：`native/core_tests/classic_shot_test.cpp`（弾の動き）や `tests/check_classic_*.gd` に1件足す。既定値のままの作品は照合値が変わらないこと。

Ex 式の技（制作画面で作る技）は `scripts/combat_skill.gd` が形を持ち、C++ へは `battle_native_types.cpp` の `add_unit_type` で渡ります。

## 4.6 演出（技や戦闘の見た目）を足す場所

見た目は計算と分けてあります。**表示の側は計算の結果（出来事・弾の位置）を読むだけ**で、戦闘の状態や乱数に触れません。だから見た目を足しても照合値は変わりません。

| 見た目 | ファイル | 何を読んで描くか |
|---|---|---|
| 戦場全体（地形・ユニット・弾・数字） | `scripts/battle_view.gd` | `battle_sim` の配列（位置・HP・弾） |
| 原作式の技の弾の絵・光・揺れ | `scripts/classic_shot_looks.gd` | 部品の欄（image・anime・bright・color・flash・shake など） |
| 大きく広げた弾の絵の拡大のしかた（滑らか・ドットのまま） | `scripts/classic_shot_looks.gd` の `SCALE_FILTERS`・`configure`・`scaled_texture` | `data/rules.json` の classic_shot_scale_filter・classic_shot_smooth_from（#2053） |
| 能力を上げる技（func status）の移動力を足すときの単位 | `scripts/classic_status.gd` の `move_scale` | 兵種の欄 classic_move_scale（#2061） |
| ユニットの情報パネルの中身（見出し・能力の今/元・技のアイコン・耐性の段階と色・顔） | `scripts/unit_profile.gd` の `model`・`stat_rows`・`skill_list`・`resist_rows` | 兵種の欄 profile・consti・face、属性の一覧の name・order、`data/rules.json` の unit_resist_levels・unit_resist_colors・unit_resist_normal（#2058・#2064） |
| ユニットの情報パネルの窓（編成画面・戦闘中の一時停止でクリック） | `scripts/unit_profile_panel.gd`、`scripts/main.gd` の `_open_profile_of_hovered`・`profile_live_stats`（今の能力） | 戦場の face_colorkey（顔の抜き色） |
| テスト戦闘の編成画面（味方・敵を自由に組む） | `scripts/test_battle_picker.gd`・`scenes/test_battle_picker.tscn`、部隊を作る計算は `scripts/test_battle_squads.gd` | 戦場のファイル（data/stage_*.json）の部隊を隊長ごとのひな形に使う。`Bridge.test_battle` で戦闘へ渡す（#2058） |
| テスト戦闘の兵種・技の一覧を使う物だけに減らす | `scripts/test_battle_squads.gd` の `trim_to_used`・`TRIM_TABLES` | 戦場の unit_defs・_battle_transform_skills（#2071） |
| テスト用の兵種（かかしなど。編成画面の一覧にだけ足す） | `scripts/test_battle_squads.gd` の `with_test_units`、`scripts/test_battle_picker.gd` の `TEST_UNITS` | `data/test_units.json`、絵は `assets/chips/scarecrow_%d.png`（#2074） |
| 編成画面が読んだ戦場を覚えておく（戦闘から戻るとき読み直さない）・情報パネルに出さない属性 | `scripts/test_battle_picker.gd` の `_cache`、`scripts/unit_profile.gd` の `_attribute_hidden` | 属性の一覧の panel_hidden（#2084） |
| 技の粒子（発射・命中・詠唱・出現） | `scripts/battle_skill_particles.gd` | 計算が出した出来事（events） |
| カットイン | `scripts/battle_cutin.gd` | 計算の知らせ `{"type": "cutin", ...}` |
| 巻き戻しの膜 | `scripts/battle_rewind_effect.gd` | 計算の知らせ `{"type": "rewind", ...}` |
| 骨組みで動く絵（モーション） | `scripts/motion_rig.gd`・`scripts/rig_battle_view.gd` | ユニットの向き・状態 |

新しい演出を足すとき：計算側が出来事（`Event`、`battle_core.h` の `EV_*`）や知らせを1つ出す → 表示側でそれを読んで描く、の2段にします。表示の側から計算の値を書き換えないでください。

## 5. 変えるときの決まり

- 乱数は `battle_core.h` の自前の乱数だけ（`rand()`・時刻は使わない）。
- ユニット・部隊は**番号の順**に処理する。辞書の並び順で結果を変えない。
- C++ の計算（`native/core/`）は Godot の型を使わない。Godot とのやりとりは `native/godot/` だけ。
- `SConstruct` は変えない（`core/*.cpp` を自動で拾うので、ファイルを足しても変えなくてよい）。

## 6. 変えたあとの確かめ方

```
# C++ の単体試験を全部（prototypes/09_strategy/native で）
bash core_tests/run_all.sh

# 照合値（prototypes/09_strategy で）
godot --headless --path . --script res://tests/check_determinism.gd
```

- 計算を変えない作り変え（分ける・名前を変える・説明を足す）では、照合値が変わらないこと。今の値は `cb28a9fe94cc8b20`（2026-12-14）。
- 計算を変える作り変えでは、照合値が変わってよいことを Issue か仕様書に書いてから変える。
- C++ を変えたら Linux 用 `.so` と Windows 用 `.dll` を組み直す（`docs/claude/build-and-test.md`）。

## 7. 古い資料との対応

仕様書（`docs/codex/tasks/`）には「battle_core.cpp の○○」と書かれた所があります。2026-12-14 に `battle_core.cpp` を上の表のファイルに分けたので、関数の名前で探してください（関数の名前と中身は変えていません）。
