# TASK-040：「形を作る」道具（回す・沿わせる・端から、混ぜ方）

- **BATCH-05 の 2 番目**。元：`codex/TASK-039-curve`。報告書 `docs/codex/reports/YYYY-MM-DD_TASK-040.md`
- Codex が書く試験：`tests/editor_shape_tool.gd`（最後に「形を作る道具の試験：成功 N、失敗 0」）

```scope
allow: prototypes/09_strategy/scripts/editor/tool_shape.gd
allow: prototypes/09_strategy/scripts/editor/tool_shape.gd.uid
allow: prototypes/09_strategy/scripts/editor/shape_math.gd
allow: prototypes/09_strategy/scripts/editor/shape_math.gd.uid
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/editor_modes.gd
allow: prototypes/09_strategy/tests/editor_shape_tool.gd
allow: prototypes/09_strategy/tests/editor_shape_tool.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```

## 1. 計算（`scripts/editor/shape_math.gd`、画面を使わない）
- `static func dist_revolve(c: Vector2i, center: Vector2i, radius: int) -> float`：`|c - center| / radius`（radius は 1 以上に）。
- `static func dist_sweep(c: Vector2i, a: Vector2i, b: Vector2i, radius: int) -> float`：線分 a–b までの最短距離 / radius（a == b なら点からの距離）。
- `static func dist_edge(c: Vector2i, a: Vector2i, b: Vector2i) -> float`：a から b への向きに沿った位置 `(c - a)・(b - a) / |b - a|²`（0〜1 に切り詰めない。a == b なら 0）。
- `static func blend(mode: String, cur: int, target: float, amount: float) -> float`：`"replace"` → target、`"add"` → cur + amount、`"max"` → max(cur, target)、`"min"` → min(cur, target)。知らない mode は replace。
- `static func plan(kind, cells_or_map, …)` のような形でなくてよいが、次の `compute` を作る：
  `static func compute(map, kind: String, a: Vector2i, b: Vector2i, radius: int, base_h: int, height: int, curve, mode: String) -> Dictionary`（{マス: 新しい高さ（0〜255 の整数、四捨五入）}）
  - 回す（"revolve"）：中心 a、半径 radius の円の中のマス（d ≤ 1）だけ。`c_val = curve.sample(d)`、target = base_h + height × c_val、amount = height × c_val。
  - 沿わせる（"sweep"）：線分 a–b から radius 以内のマスだけ。値の決め方は回すと同じ。
  - 端から（"edge"）：地図の全部のマス。d = dist_edge。d < 0 のマスは変えない。d > 1 のマスは d = 1 として扱う。
- 返す辞書には、変わらないマスも含めてよいが、範囲の外のマスは含めない。

## 2. 道具（`scripts/editor/tool_shape.gd`）
- 名前「形を作る」、キー `KEY_F`（使われていなければ。使われていたら報告書に書いて別のキー）。`editor_main.gd` の `TOOLS` で **`tool_mask` のすぐ後**に入れる（`ed.tools` の 0〜8 番は変えない）。`editor_modes.gd` の高さのモードの道具に、`tool_height` の次に足す。
- 設定：`kind`（"revolve" 回す／"sweep" 沿わせる／"edge" 端から）、`radius`（1〜256、初期 12）、`height`（-255〜255、初期 24。マイナスでくぼむ）、`base_from_click := true`（下の高さ＝始めのマスの今の高さ。false なら `base_h` の数値）、`base_h`（0〜255）、`mode`（"replace"／"add"／"max"／"min"、初期 "max"）、`shape: ShapeCurve`（初期 preset "hill"）。
- 操作：回すはクリックした所が中心（ドラッグで半径を決めてもよい：ドラッグしたら radius = 中心からの距離）。沿わせる・端からは始め→終わりへドラッグ。確定は 1 つの記録「形を作る」。書き込みは `editor.set_cell`（守りが効く）。高さの道具の「高さの刻み」（`snap_step`）を同じようにかける（`HeightShapes.snap`）。
- 下の窓：この道具を選んでいる間、高さのモードの `BottomDock` には断面の窓の代わりに TASK-039 のカーブの窓を出し、`shape` を編集できる（道具を変えたら断面の窓に戻る）。
- 下見：ドラッグ中、変わるマスの範囲を地図に薄く描く。状態の文字に「回す：半径 12、高さ +24、混ぜ方 高い方」のように出す。
- 設定の置き場所：TASK-036 の形に合わせる（`build_quick` に kind・radius・height・mode、`sections` に「下の高さ」「説明」）。

## 3. 試験で確かめること
1. `dist_revolve`・`dist_sweep`（線分の途中・端の外・a == b）・`dist_edge`（a・b・中間・a より手前でマイナス・b より先で 1 より大）の値。
2. `blend` の 4 つと知らない mode。
3. `compute` 回す：40×40 平ら（高さ 4）、中心 (20,20)、半径 10、height 20、hill、replace、base 4 → 中心 24、(30,20) は 4、(31,20) は辞書に無い、(25,20) は 4 + 20 × hill.sample(0.5) の四捨五入。
4. 沿わせる：線 (5,10)–(30,10)、半径 3 → (15,10) が最大、(15,14) は辞書に無い。
5. 端から：(0,0)→(39,0)、height 30、hill → x が大きいほど低い（x=0 で 34、x=39 で 4）。
6. 混ぜ方：高い山 (高さ 50) がある所に max で丘を作ると 50 のまま、min だと低くなる、add は足される。
7. height がマイナスでくぼむ（bowl でなくても）。0〜255 に切り詰める。
8. エディター：道具が高さのモードにあり、`ed.tools` の 0〜8 番の名前が前と同じ。キーで選べる。
9. クリック（回す）で地図が変わり、記録が 1 つ増える（名前「形を作る」）。元に戻すで戻る。
10. 沿わせる・端からのドラッグで変わる。
11. 守ったマスは変わらない。刻み 6 で全部 6 の倍数。
12. この道具を選ぶと下の窓がカーブの窓、高さの道具に戻すと断面の窓。カーブの窓で点を動かすと、次に作る形が変わる。
13. 真上の画面（top）でも同じ結果になる（9 を top で）。
14. ERROR・leaked が出ない。

## 4. 確認の手順
試験 → 今までの全部の試験と照合値 7 本 → 写真（回すで丘、沿わせるで土手、端からで大きな斜面、steps で棚田。各 1 枚）→ `check_scope.py --base origin/codex/TASK-039-curve` NG 0 → `git status` きれい。
