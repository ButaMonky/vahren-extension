# TASK-039：形のカーブ（データと、カーブを編集する窓）

- **BATCH-05 の 1 番目**（BATCH-05.md を先に読む）。元：`codex/TASK-038-section`。報告書 `docs/codex/reports/YYYY-MM-DD_TASK-039.md`
- Codex が書く試験：`tests/editor_curve.gd`（最後に「カーブの試験：成功 N、失敗 0」）

```scope
allow: prototypes/09_strategy/scripts/editor/shape_curve.gd
allow: prototypes/09_strategy/scripts/editor/shape_curve.gd.uid
allow: prototypes/09_strategy/scripts/editor/curve_edit.gd
allow: prototypes/09_strategy/scripts/editor/curve_edit.gd.uid
allow: prototypes/09_strategy/tests/editor_curve.gd
allow: prototypes/09_strategy/tests/editor_curve.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```

## 1. データ（`scripts/editor/shape_curve.gd`、`extends RefCounted`）
Godot の `Curve`（点ごとに左右の傾き＝ベジェと同じ考え）を中に持つ。横 0〜1 = 距離（0 が基準、1 が端）、縦 0〜1 = 高さの割合。
- `var curve := Curve.new()`（`min_value = 0`、`max_value = 1`）
- `static func from_points(pts: Array) -> ShapeCurve`：`pts` は `[[x, y, 左の傾き, 右の傾き, "smooth" か "corner"], …]`。x の順に並べ直す。x・y は 0〜1 に切り詰める。"corner" の点は左右の傾きを `Curve.TANGENT_LINEAR` に、"smooth" は `TANGENT_FREE`。点が 2 つ未満なら `[[0,1,0,0,"smooth"],[1,0,0,0,"smooth"]]`。
- `func to_points() -> Array`：上と同じ形で返す（保存用。読み直して同じになる）。
- `func sample(d: float) -> float`：`curve.sample(clampf(d, 0, 1))` を 0〜1 に切り詰める。
- `func add_point(x, y) -> int`・`func remove_point(i) -> void`（両端の点は消さない）・`func move_point(i, x, y) -> void`（両端の点の x は 0 と 1 のまま）・`func set_corner(i, on: bool)`。
- `static func preset(name: String) -> ShapeCurve`：組み込みの形 `"hill"`（なだらかな丘：0→1, 0.5→0.5, 1→0 のなめらか）、`"peak"`（とがった山：(0,1)(0.35,0.3)(1,0) corner なし）、`"plateau"`（台地：(0,1)(0.6,1)(0.8,0)(1,0)、0.6 と 0.8 は corner）、`"bowl"`（すり鉢：hill の上下逆＝ (0,0)(0.5,0.5)(1,1)）、`"bank"`（土手：(0,1)(0.3,1)(1,0)）、`"steps"`（棚田：0〜1 を 4 段の階段。各段の端は corner）。知らない名前は hill。

## 2. カーブを編集する窓（`scripts/editor/curve_edit.gd`、`extends Control`）
- `var shape: ShapeCurve`、`signal changed`
- 描く：方眼（0.25 ごと）、カーブの線（64 点に分けて折れ線）、点（corner は四角、smooth は丸）。
- 操作：点を左ドラッグで動かす。何も無い所を左ダブルクリックで点を足す。点を右クリックで消す（両端以外）。Ctrl+左クリックで corner／smooth の切り替え。どの操作の後も `changed` を出す。
- 座標の変換：`func to_view(p: Vector2) -> Vector2`・`func from_view(v: Vector2) -> Vector2`（逆になっていること）。点の当たり判定は 8px 以内。

## 3. 試験で確かめること
1. `from_points` の既定（点 1 つ以下）で `sample(0)=1`、`sample(1)=0`。
2. `to_points` → `from_points` で同じ点の並びに戻る（3 つの preset で）。
3. x の順でない点を渡しても並べ直す。範囲外の x・y は切り詰める。
4. `sample` は 0〜1 の外の d でも端の値。結果は 0〜1。
5. corner の点の左右の傾きのモードが LINEAR、smooth は FREE。
6. 両端の点は `remove_point` で消えない。`move_point` で両端の x は変わらない。
7. 6 つの preset が作れ、`plateau.sample(0.3) == 1`、`steps` は 4 種類の値の段になる（d を 0.05 刻みで調べて、値が 4 種類に集まる。誤差 0.02 以内）、`bowl.sample(0) == 0`。知らない名前は hill と同じ。
8. `curve_edit`：`from_view(to_view(p)) ≈ p`（3 点）。点の上で右クリックの入力 → 点が減り `changed` が出る。ダブルクリックで点が増える。ドラッグで点が動く。Ctrl+クリックで corner が切り替わる。
9. 最後に ERROR・leaked が出ない（試験で作った部品は消す）。

## 4. 確認の手順
試験 → 今までの全部の試験と照合値 7 本 → カーブの窓の写真（preset を 3 つ）→ `check_scope.py --base origin/codex/TASK-038-section` NG 0 → `git status` きれい。
