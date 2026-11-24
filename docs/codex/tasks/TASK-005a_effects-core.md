# TASK-005a：効果の土台（C++）— 毒・やけど・足止めなどを、重なり・時間・耐性つきで計算する

- 依頼した人：Claude
- 作業する人：Codex
- 元のブランチ：`prototypes-02-09`（**PR #10（TASK-006）を取り込んだ後**。`git log --oneline -8` に `0320c04` があることを確かめる。無ければ始めずにユーザーに伝える）
- 作業ブランチ：`codex/TASK-005a-effects-core`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-005a.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/check_effects.gd`
- **C++ を変えてよいタスク**です。`AGENTS.md` 7 章を必ず読んでから始めてください。
- 設計の元：Claude Docs「D-01 地形と効果のデータの形（案）」の 2 章・6 章。

---

## 0. 何のための作業か
効果（毒・やけど・足止め・守りなど）は、今は「かかっているか」の印だけで、戦闘には何も効いていません。
この作業では、**C++ の戦闘の計算に「効果」の仕組みを足します**：
- 効果の定義（重なり方・上限・続く時間・間隔・体力の増減・速さなどの倍率・耐性）を登録できる。
- 地形の種類ごとに「上にいるとかかる効果」と「分類の印（水・神聖など）」を登録し、マスごとに地形の種類を持つ。
- 効果範囲（ゾーン）からも効果をかけられる。技など（後で作る）から1回だけかけることもできる。
- ユニットの種類ごとに、耐性と「その印の地形にいる間だけかかる効果」を持てる。

**この作業では、データの読み込み（`effects.json` などを読んでこの仕組みに渡す GDScript）は作りません**（次の TASK-005c でやる）。
なので、今のゲームの動きと照合値は**変わりません**（効果の定義が1つも登録されていないと、新しい処理は何もしない）。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_core.cpp
allow: prototypes/09_strategy/native/godot/battle_native.h
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/tests/check_effects.gd
deny: prototypes/09_strategy/bin/libbattle.linux.x86_64.so
deny: prototypes/09_strategy/native/third_party/**
```

## 2. 変えること
この仕様書と同じフォルダの **`TASK-005a.diff`** に、Claude が作業用の環境で試した差分があります。
`git apply docs/codex/tasks/TASK-005a.diff` で当ててかまいません（当たらなければ、下の説明どおりに手で書く）。
**差分を当てたら、下の説明と見比べて、全部の場所が入っていることを確かめ、報告書に「確かめた」と書いてください。**

### 2-1. データの形（`battle_core.h`、`struct UnitType` より前に置く）
| 構造体 | 中身 |
|---|---|
| `EffectDef` | `stack`（0 = add 足す、1 = max 強い方、2 = refresh 1 重のまま時間を戻す。初期値 2）、`max_stacks`（1）、`duration_ticks`（0 = かけ続けられている間だけ）、`period_ticks`（30）、`hp_per_period`（0）、`speed_mul`・`atk_mul`・`cooldown_mul`（1）、`def_add`・`range_add`（0）、`fly_immune`（false）、`resist`（耐性の番号。-1 = なし） |
| `EffectApply` | `def`（効果の番号）、`stacks`（1 回にかける重なり、初期値 1） |
| `TerrainKind` | `applies`（`EffectApply` の並び）、`tags`（分類の印のビット、32 個まで） |
| `ActiveEffect` | `def`、`stacks`、`expire_tick`（この刻み以降で消える） |

- `Zone` に `int effect_def = -1, stacks = 1;` を足す。
- `UnitType` に `std::vector<float> resist;`（耐性の番号ごとの強さ）と `std::vector<std::pair<int, EffectApply>> tag_applies;`（印の番号と効果）を足す。
- `Unit` に `std::vector<ActiveEffect> active;`（効果の番号の順に並べる）と、`float m_speed = 1, m_atk = 1, m_cooldown = 1, m_def = 0, m_range = 0;`（効果で変わった数値）を足す。
- `enum EventType` に `EV_EFFECT = 4` を足す（効果で体力が変わった。`b` = ユニット、`value` = 増減）。
- `Battle` に：`tick_rate()`、`add_effect_def()`、`add_terrain_kind()`、`set_cell_kinds()`、`set_cell_kinds_at()`、`set_unit_type_resist()`、`add_unit_type_tag_apply()`、`apply_effect()`（public）と、`effect_defs`・`terrain_kinds`・`cell_kind`・`resist_of()`・`add_stacks()`・`update_effects()`（private）。

### 2-2. 効果をかける（`add_stacks(u, def, stacks, ground)`）
1. 番号が範囲外か `stacks <= 0` なら何もしない。
2. `ground`（地形・効果範囲から）で、飛んでいて `fly_immune` なら何もしない。
3. 耐性（`resist_of`）が 1.0 以上なら何もしない。
4. 消える刻み：`duration_ticks > 0` なら「今の刻み ＋ duration_ticks」、0 なら「今の刻み ＋ period_ticks ＋ 1」（次の間隔でかけ直されなければ消える）。
5. もうかかっていれば：add は `min(上限, 今 + stacks)`、max は `max(今, min(上限, stacks))`、refresh は 1。消える刻みは「今のものと新しいものの遅い方」。
6. かかっていなければ、効果の番号の順の位置に入れる（add / max は `min(上限, stacks)`、refresh は 1）。

### 2-3. 毎刻みの処理（`update_effects()`、`step()` の `apply_hazards()` の直後に呼ぶ）
効果の定義が1つも無ければ、すぐ戻る（今のゲームの動きを変えないため）。ユニットの番号の順に：
1. 消える刻みを過ぎた効果（`tick >= expire_tick`）を消す。
2. 足元のマスの地形の種類の `applies` を順に、その効果の `period_ticks` で割り切れる刻みだけ `add_stacks(..., ground = true)`。
   続けて、ユニットの種類の `tag_applies` のうち、地形の `tags` に印があるものを同じ条件で `add_stacks(..., ground = false)`。
   続けて、登録の順に効果範囲（`effect_def >= 0` のもの）に入っていれば同じ条件で `add_stacks(..., ground = true)`。
3. かかっている効果を番号の順に見て、`f = 1 − 耐性` として：
   - 間隔の刻みなら、体力の増減に `hp_per_period × 重なり × f` を足す。
   - 速さ・攻撃・間隔の倍率は `1 + (倍率 − 1) × f` を掛け合わせ、守り・射程は `足す数 × f` を足し合わせる。
4. 計算した数値を `m_speed` などに入れる。体力の増減が 0 でなければ、体力に足し（最大体力を超えない）、`EV_EFFECT` を出し、0 以下なら今の `kill()` で倒す。

### 2-4. 数値を使う所（4 か所。効果が無いときは今と全く同じ計算になるように、掛け算・足し算の形をこのとおりにする）
- `move_to()`：`float spd = t.speed * mult * u.m_speed;`
- `update_unit()` で攻撃した後：`u.cooldown = t.cooldown * u.m_cooldown;`
- `can_attack()`：`float reach = t.reach + u.m_range;`
- `attack()`：`float base = std::max(1.0f, t.atk * u.m_atk - (ot.def + o.m_def));`

### 2-5. Godot から使う口（`battle_native`）
| 関数 | 中身 |
|---|---|
| `add_effect_def(def: Dictionary) -> int` | キー：`stack`（"add" / "max" / "refresh"）、`max_stacks`、`duration_sec`、`period_sec`、`hp_per_period`、`speed_mul`、`atk_mul`、`cooldown_mul`、`def_add`、`range_add`、`fly_immune`、`resist`（整数）。秒は「秒 × tick_rate を四捨五入」で刻みにする（`duration_sec` が 0 以下なら 0、`period_sec` は最低 1 刻み）。**`set_rules` の後に呼ぶ** |
| `add_terrain_kind(applies: Array, tags: int) -> int` | `applies` は `{"def": 番号, "stacks": 重なり}` の配列 |
| `set_cell_kinds(kinds: PackedInt32Array)` | マスの番号の順に地形の種類の番号（-1 = 効果なし） |
| `set_cell_kinds_at(cells, kinds)` | 一部のマスだけ変える（地形の変化用） |
| `add_zone_effect_circle(cx, cy, r, def, stacks)` / `add_zone_effect_rect(x0, y0, x1, y1, def, stacks)` | 効果をかける効果範囲 |
| `set_unit_type_resist(type, resist: PackedFloat32Array)` | 耐性の番号の順の強さ |
| `add_unit_type_tag_effect(type, tag, def, stacks)` | その印の地形にいる間だけかかる効果 |
| `apply_effect(unit, def, stacks)` | 1 回だけかける（技・ギミック・試験用。`ground = false`） |
| `get_unit_effects(unit) -> PackedInt32Array` | `[効果の番号, 重なり, 残りの刻み]` を並べたもの |
| `get_unit_mods(unit) -> PackedFloat32Array` | `[速さ, 攻撃, 間隔, 守り, 射程]` |

全部 `_bind_methods()` に登録する（`set_rules` の次）。`battle_native.h` に `#include <godot_cpp/variant/array.hpp>` を足す。

### 2-6. コメント
足した構造体・関数・変数には、日本語で「何のためか」を1〜2行書く。

## 3. 組み立て
`prototypes/09_strategy/native` で `scons platform=windows target=template_release use_mingw=yes`。

## 4. 確認の手順（全部やって、出力をそのまま報告書に貼る。`--headless`）
1. `res://tests/check_effects.gd` → 最後に `効果の試験：成功 22、失敗 0`、終了コード 0。`効果ありの照合値：` の行も貼る（Claude が Linux 版と比べる）。
2. 今までの照合値が**変わらない**こと：
   - `check_determinism.gd` → `hash=cb28a9fe94cc8b20`、`check_switch.gd` → `hash=cff916ab0a8e1e91`
   - `check_strategy.gd` → `同じ種で同じ結果：はい　hash=dcedb91280542acf`
   - `check_climb.gd` → `成功 15、失敗 0`、`階段あり` の照合値 `13ab8986ad71cb77`
   - `check_structures.gd` → エラーなく最後まで
   1 文字でも違ったら失敗。直さずに原因の見当を報告書に書いて止める。
3. `res://tests/bench_sim.gd` の「1刻み 平均」の行を貼る（重くなっていないかを見る）。
4. 範囲の検査：`python tools/check_scope.py --spec docs/codex/tasks/TASK-005a_effects-core.md --base origin/prototypes-02-09` → NG 0 件。
5. `git status` がきれい。

## 5. やってはいけないこと
- `check_effects.gd` を変える。
- GDScript（`battle_sim.gd` など）や `data/` を変える（データの読み込みは次の TASK-005c）。
- `SConstruct`・`native/third_party/` を変える。
- 2-3 の処理の順番（ユニットの番号の順、効果の番号の順、地形 → 印 → 効果範囲の順）を変える。
- 2-4 の式の形を変える（効果が無いときに今と同じ結果になるための形）。

## 6. 終わったときの状態（チェックリスト）
- [ ] 4 章の 1〜5 が全部できた
- [ ] 報告書：4 章の出力、差分と 2 章を見比べた結果、組み立てのコマンドと最後の 20 行
- [ ] `AGENTS.md` 3 章の「終わり方」どおりに push して、プルリクエストを出した（取り込みはしない）
