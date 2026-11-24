# TASK-038：真横の断面の窓（高さのモードの下の窓）

- まとめ：**BATCH-04 の 3 番目（最後）**（`BATCH-04.md` を先に読むこと。見本の差分はなく、実装も試験も Codex が書く）
- 作業ブランチ：`codex/TASK-038-section`（元：`codex/TASK-037-top-view`）
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-038.md`
- Codex が書く試験：`prototypes/09_strategy/tests/editor_section.gd`（最後に「断面の窓の試験：成功 N、失敗 0」）
- C++ は変えません。

## 0. 目的
坂の傾き・崖の高さ・登れるかは、真横から見ないと分からない。高さのモードの下の窓（TASK-036 の `BottomDock`、`"section"`）に、地図を真横に切った**断面**を出し、窓の中をなぞって高さを描けるようにする。後で作る「カーブで形を作る道具」（BATCH-05）でもこの窓を使い回すので、計算と描画を分けて作る。

## 1. さわってよいファイル
```scope
allow: prototypes/09_strategy/scripts/editor/section_view.gd
allow: prototypes/09_strategy/scripts/editor/section_view.gd.uid
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/tests/editor_section.gd
allow: prototypes/09_strategy/tests/editor_section.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```

## 2. 断面の窓（`scripts/editor/section_view.gd`、新規、`extends Control`）
### 2-1. 持つもの
- `var editor`
- `var line_mode := "row"`：`"row"`（マウスのある横の列 = 同じ y）／`"column"`（同じ x）／`"line"`（2 点で引いた線）
- `var locked := false`：true のとき、マウスが動いても列を変えない
- `var line_a := Vector2i(-1, -1)`、`var line_b := Vector2i(-1, -1)`：`"line"` のときの両端
- `var _row := 0`、`var _col := 0`：今の列（マウスの下のマスで更新。locked なら更新しない）

### 2-2. 計算（画面に頼らない。試験はここを中心に）
- `func cells() -> Array[Vector2i]`：断面のマスの並び。row なら `(0, _row)`〜`(w-1, _row)`、column なら `(_col, 0)`〜`(_col, h-1)`、line なら `Shapes.line_cells(line_a, line_b, 0, map)`（`scripts/editor/shapes.gd`。両端が決まっていなければ空）。
- `func heights() -> PackedInt32Array`：`cells()` の各マスの高さ（足場の物の上なら、歩ける面 `map.surface_at(i)` を使う）。
- `func steep() -> Array[int]`：となりとの差が `rules.max_step` を超える所の番号 k（k と k+1 の間）の一覧。
- `func value_range() -> Vector2i`：縦の目盛りの範囲。下 = 0、上 = 断面の最大の高さ + 10 を 10 の倍数に切り上げ（最低 20）。
- `func index_at(px: float) -> int`、`func height_at(py: float) -> int`：窓の中の点 → 断面の番号・高さ（切り詰める）。逆の `func point_of(k: int, h: int) -> Vector2` も作る（描画と試験で使う）。

### 2-3. 描画（`_draw`）
- 横軸 = 断面の番号（左から右）、縦軸 = 高さ（下が 0）。地面を塗りつぶした形で描く（各マスの地形の色）。水などの通れない地形の所は、その色で上に薄い帯。
- 登れない所（`steep()`）は、その段差の縦線を赤（`Color.RED`、太さ 2）で描く。
- 守ったマス（`editor.is_masked`）の所は、その列の背景を薄い青。
- マウスの下のマスの位置に縦の目印（白）。左上に「横の列 y = 12」「縦の列 x = 30」「線 (3, 4) → (20, 9)」のような説明。右上に「登れない段差 N か所」。
- 地図の高さが変わったら描き直す（`editor.revision` が変わったら）。

### 2-4. 窓の中の部品（窓の上の小さな帯）
- 「横の列」「縦の列」「線を引く」のボタン（どれか 1 つ）。「線を引く」を押すと、次の 2 回の地図の左クリックを `line_a`・`line_b` にする（その間は道具で塗らない）。
- 「固定」チェック（locked）。

### 2-5. なぞって高さを描く
- 窓の中を左ボタンでドラッグすると、通った番号のマスの高さを、その点の高さ（`height_at`）にする。高さの道具の「高さの刻み」（`snap_step`）にそろえる。ドラッグを速く動かして番号を飛ばしたときは、間の番号も、2 点の間をまっすぐ結んだ高さで埋める。
- 1 回のドラッグを 1 つの記録にする（`editor.begin_edit()`〜`editor.end_edit()`、記録の名前は「断面で描く」）。書き込みは `editor.set_cell` を使う（守りが効く）。
- 計算の関数：`func paint(k0: int, h0: int, k1: int, h1: int) -> void`（k0〜k1 の番号を、h0〜h1 をまっすぐ結んだ高さにする）。ドラッグはこれを呼ぶ。

## 3. つなぎ（editor_main.gd）
- 高さのモードの `BottomDock` に、TASK-036 の仮の Label の代わりに断面の窓を出す。ほかのモードでは出さない。
- 断面の窓の上にマウスがあるときは、地図の道具で塗らない。

## 4. 試験で確かめること（`tests/editor_section.gd`）
1. 高さのモードにすると `BottomDock` の中に断面の窓がある。地形のモードでは見えない。
2. 30×20 の平らな地図（高さ 4）：row で `_row = 5` のとき `cells().size() == 30`、`cells()[0] == Vector2i(0, 5)`、`heights()` が全部 4、`steep()` が空。column で `_col = 7` のとき `cells().size() == 20`、`cells()[3] == Vector2i(7, 3)`。
3. line：`line_a = (2, 2)`、`line_b = (12, 7)` で `cells()` の最初が (2, 2)、最後が (12, 7)。両端が無いとき空。
4. マス (10, 5) を 30 にすると、row 5 の `steep()` が `[9, 10]`（9→10 と 10→11 の 2 か所）。
5. 足場の物（例：城壁 `wall_stone`）を置いたマスの `heights()` は、地面ではなく物の上の高さ。
6. `value_range()`：最大 4 なら `(0, 20)`、最大 30 なら `(0, 40)`、最大 41 なら `(0, 60)`。
7. `point_of` と `index_at`・`height_at` が逆になっている（3 組以上：`index_at(point_of(k, h).x) == k`、`height_at(point_of(k, h).y) == h`）。
8. `paint(3, 4, 8, 14)`：番号 3〜8 のマスが 4, 6, 8, 10, 12, 14。1 つの記録で、元に戻すと全部 4 に戻る。記録の名前「断面で描く」。
9. 高さの刻みを 6 にして `paint(0, 4, 0, 13)` → 12。
10. 守ったマスは `paint` で変わらない。
11. ドラッグ（窓に `InputEventMouseButton` と `InputEventMouseMotion` を送る）で、番号を飛ばしても間が埋まる。ドラッグの後、記録が 1 つ増える。
12. locked のとき、マウスの下のマスが変わっても `_row` は変わらない。外すと変わる。
13. 「線を引く」→ 地図を 2 回クリック（`_hover` を決めて左クリックの入力）→ `line_mode == "line"`、`line_a`・`line_b` がそのマス。その 2 回のクリックで地図の高さは変わらない。
14. 真上の画面（TASK-037 の top）でも断面の窓が動く（2 と 8 を top でももう一度）。
15. 最後に ERROR・leaked が出ない。

## 5. 確認の手順
1. `res://tests/editor_section.gd` → 失敗 0。
2. `BATCH-04.md` の 3 章の今までの試験を全部と、`tests/editor_modes.gd`・`tests/editor_top_view.gd`。照合値 7 本が変わらない。
3. 谷の地図で、川を横切る列の断面を出した写真と、城の地図で城壁と階段を通る線の断面を出した写真。`docs/codex/reports/TASK-038/` に置く。
4. `python tools/check_scope.py --spec docs/codex/tasks/TASK-038_section.md --base origin/codex/TASK-037-top-view` → NG 0 件。
5. `git status` がきれい。

## 6. やってはいけないこと
- 今ある `tests/` のファイルを変える。断面の窓を高さのモード以外に出す。地図の計算（BattleMap）を変える。
