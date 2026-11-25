# TASK-044：断面の窓で、まとめてなだらかに動かす（比例編集・範囲を選んで動かす・幅）

- BATCH-06 の 3 番目。報告書 `docs/codex/reports/YYYY-MM-DD_TASK-044.md`。Codex が書く試験 `tests/editor_section_prop.gd`（最後に「断面の比例編集の試験：成功 N、失敗 0」）

```scope
allow: prototypes/09_strategy/scripts/editor/section_view.gd
allow: prototypes/09_strategy/scripts/editor/section_math.gd
allow: prototypes/09_strategy/scripts/editor/section_math.gd.uid
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/tests/editor_section_prop.gd
allow: prototypes/09_strategy/tests/editor_section_prop.gd.uid
allow: prototypes/09_strategy/tests/*.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```

## 1. 考え方（設定を増やさず、ホイールと見える形で決める）
断面の窓に 3 つの「つかみ方」を足す。今の「なぞって描く」も残す。窓の上の帯で選ぶ：**なぞる**（今まで）／**引っぱる**（比例編集）／**選んで動かす**。
- **引っぱる（Blender の比例編集）**：断面の 1 点を上下にドラッグすると、その点が動き、まわりの点も距離に応じてなだらかについてくる。
  - 影響の**半径**（断面の上で何マス先まで動くか）：ドラッグ中に**ホイール**で ±1（初期 5、0〜64）。窓に半径の範囲を薄い色で出し、地図にも影響するマスを薄く出す。
  - 効き方の曲線は、高さの道具の「効き方」（なめらか・丸・とがり・平ら。`HeightShapes.falloff_weight`）を使う（新しい設定を作らない）。
  - 動く量：中心は Δh、距離 k のマスは `Δh × falloff_weight(効き方, k / (半径 + 1))`。
- **選んで動かす**：窓の中を横にドラッグして範囲（番号 k0〜k1）を選び、その範囲の上で上下にドラッグすると、範囲全体が同じだけ動く。範囲の両端の外側は「半径」の分だけ、効き方の曲線でなだらかにつなぐ（半径 0 なら段差のまま）。
- **幅（断面と直角の向き）**：今は断面の線の上の 1 列だけが変わる。**Shift+ホイール**で「幅」（初期 0、0〜32）を変えると、断面と直角の向きに、両側へ幅マスずつ同じ変化を広げる（線から離れるほど、同じ効き方で弱くなる）。地図に影響するマスの帯を薄く出す。これで「なぞる」「引っぱる」「選んで動かす」の全部が、帯で効く。
- どれも、高さの刻み（`snap_step`）と守りが効く。1 回のドラッグを 1 つの記録（名前「断面で動かす」）。

## 2. 計算（`scripts/editor/section_math.gd`、画面を使わない）
- `static func pull(n: int, center: int, dh: float, radius: int, falloff: String) -> PackedFloat32Array`：長さ n の、各番号の動く量。
- `static func move_range(n: int, k0: int, k1: int, dh: float, radius: int, falloff: String) -> PackedFloat32Array`：範囲は dh、外側 radius 分はなだらか、それより外は 0。
- `static func band(cells: Array[Vector2i], width: int, falloff: String, map) -> Dictionary`：断面の各マス → `[[マス, 重み], …]`（そのマス自身は重み 1、直角の向きに 1〜width マス離れたマスは `falloff_weight(効き方, 距離 / (width + 1))`。地図の外は除く。row なら直角は縦、column なら横、line なら線の向きに直角で一番近い 4 方向の向き）。同じマスが 2 つの断面のマスから選ばれたら、重みの大きい方。
- 最後の高さ = 元の高さ + 動く量 × 重み を四捨五入、刻みにそろえ、0〜255。

## 3. 試験で確かめること
1. `pull`：中心は dh、半径の外は 0、平らな効き方なら半径の中は全部 dh、なめらかなら中心から離れるほど小さい（左右対称）。端の近くの中心でも落ちない。
2. `move_range`：範囲の中は dh、半径 0 なら外は 0、半径 3 なら外側 3 マスがなだらか、その外は 0。
3. `band`：row の断面で幅 2 → 各マスの上下 2 マスずつが入る、重みは離れるほど小さい、地図の外は入らない。幅 0 なら断面のマスだけ。column・line でも向きが直角になる。
4. 窓で「引っぱる」：平らな地図の中心を +12 ドラッグ → 中心 +12、まわりがなだらか、記録 1 つ（「断面で動かす」）、元に戻すで全部戻る。
5. ドラッグ中のホイールで半径が変わり、結果が変わる。Shift+ホイールで幅が変わり、断面と直角の向きのマスも変わる。
6. 「選んで動かす」：範囲を選んで -8 → 範囲が全部 -8、外側は半径の分なだらか。
7. 刻み 6・守ったマス・0〜255 の切り詰め。
8. 今の「なぞる」も前と同じに動く（TASK-038 の試験が通る）。真上の画面でも動く。
9. 今の試験が全部通る。ERROR・leaked が出ない。
