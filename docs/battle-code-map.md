# 戦闘のプログラムの地図

戦闘・技・CPU の判断を**後から作り変える・付け足す**ときに、どこを見ればよいかをまとめた案内です（#2023）。
対象は現在の本体 `prototypes/09_strategy/`。ファイルの場所はこのフォルダーからの相対で書きます。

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
| `battle_unit.cpp` | 1体の行動（近くの敵を探す・攻撃を始める・技の予約・歩き方の選び分け） | `update_unit` |
| `battle_movement.cpp` | 歩く・押し合い | `move_to`・`separate` |
| `battle_shots.cpp` | 飛び道具（弾・ビーム・貫通・跳ね返り・連鎖・範囲・地面の効果） | `launch_projectile`・`advance_*` |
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

1. 近くの敵を探す升目を作り直す（`build_grid`）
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
| `skill_hit_lua.gd`・`skill_cast_lua.gd`・`target_pick_lua.gd`・`effect_period_lua.gd` | 技の Lua（命中したとき・使う直前・対象選び・効果の周期） |
| `battle_summons.gd` | 召喚の係（兵種・強さ・陣営・つなぐ・消す） |
| `effect_data.gd` | 効果・地形のデータをそろえる |
| `unit_stats.gd`・`growth.gd`・`battle_growth.gd` | 能力の名前の読み替え・成長・経験値 |
| `battle_objectives.gd` | 勝ち条件 |
| `battle_rewind.gd` | 巻き戻し |

## 4. 作り変える・付け足すときの入口（差し替え口の一覧）

| したいこと | まず見る所 | 足し方の要点 |
|---|---|---|
| **CPU の思考パターンを足す** | `battle_tactics.h`（差し込み口の一覧と手順）、手本は `battle_tactics_ex.cpp` | `MOVE_STYLE_*` に番号を1つ → 新しいファイルに型（部隊の作戦・兵の狙い・歩き方）を書く → friend と `Battle::tactics()` に1行ずつ → `move_styles.gd` の表に名前。既存の型は変えない |
| 今の Ex の狙い方を変える | `battle_tactics_ex.cpp` | 今は60刻みごとに一番近い敵の部隊。新しい型として足すと元の動きを残せる |
| 攻城の判断を変える | `siege_ai.gd` | 選択肢と点数の重みはデータ。選択肢を足すなら `_choose`（点数付け）と `_apply`（命令にする）に足す |
| 戦略マップの CPU を変える | `strategy/core.gd` の `cpu_next` | 行動の候補を順に調べて1つ返す形 |
| **原作式の技の欄を足す** | `classic_skill.gd` の `FIELDS` → `battle_sim.gd` で C++ へ渡す所 → `classic_core.cpp`／`battle_classic.cpp` | 欄の表に1行足すと、エディター・検査・Lua 書き出しに出る。動きは C++ 側に足す |
| Ex 式の技の種類（弾の種類）を足す | `battle_shots.cpp` | 弾の入れ物と `advance_xxx` を足し、`step` の⑤に「あれば動かす」を1行 |
| **ステータス・ダメージの式を変える／新しい能力の型を足す** | `battle_combat.h`（差し込み口の一覧と手順） | 新しいファイルに型を書く → `battle_core.h` の friend に1行 → `battle_combat.cpp` の `Battle::combat()` で選ぶ。今の Ex 式・原作式は残る |
| 効果（状態）の種類を足す | データ（`data/effects`）。仕組みは `battle_effects.cpp` | ほとんどはデータだけで足せる |
| 対象選びの形・絞り込みを足す | `battle_support.cpp` の `select_targets` | 仕様 `docs/codex/tasks/BATTLE-TARGET-SELECT.md` |
| 召喚の決まりを変える | `battle_summons.gd`（GDScript）・`battle_summon.cpp` | 仕様 `BATTLE-SUMMON-SKILLS.md` |
| Lua から読める情報を足す | `skill_hit_lua.gd` ほか | 足したら `docs/codex/tasks/LUA-INFO-CATALOG.md` に書く |
| 道の探し方を変える | `battle_pathfind.cpp` の `find_path_mt` | 引数：動き方の種類・出発・行き先 |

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
