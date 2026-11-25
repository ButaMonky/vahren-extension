# TASK-048：スポイトと、ものさし
- BATCH-07 の 4。試験 `tests/editor_pick_measure.gd`。
```scope
allow: prototypes/09_strategy/scripts/editor/*.gd
allow: prototypes/09_strategy/scripts/editor/*.gd.uid
allow: prototypes/09_strategy/tests/*.gd
allow: prototypes/09_strategy/tests/*.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```
## 決まり
- **Alt+左クリック**（どの道具でも）＝スポイト：地形を塗る道具なら地形、高さの道具なら「そろえる高さ」と「終わりの高さ」、形を作る道具なら「下の高さ」、物を置く道具なら、その物の種類を、クリックしたマスから取る。今の右クリックの採り方は残す。
- **ものさし（M キー…使われていれば別のキー。報告書に）**：押している間、2 点をドラッグすると、地図の上に線と「距離 N マス・高さの差 ±N・登れる/登れない（直線の上で一番大きい段差）」を出す。離すと消える。記録には入れない。
## 試験で確かめること
1. 各道具での Alt+クリックの採り方（4 つの道具）。地図は変わらず、記録も増えない。
2. ものさしの距離・高さの差・直線の上の一番大きい段差の値（関数で）。表示が消える。
3. 今の試験が通る。
