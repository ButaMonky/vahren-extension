# TASK-037：真上から見た画面に切り替える

- まとめ：**BATCH-04 の 2 番目**（`BATCH-04.md` を先に読むこと。見本の差分はなく、実装も試験も Codex が書く）
- 作業ブランチ：`codex/TASK-037-top-view`（元：`codex/TASK-036-modes`）
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-037.md`
- Codex が書く試験：`prototypes/09_strategy/tests/editor_top_view.gd`（最後に「真上の画面の試験：成功 N、失敗 0」）
- C++ は変えません。**エディターだけ**の表示で、ゲームの画面（`battle_view.gd`）は変えない。

## 0. 目的
斜めの画面では手前の山に奥が隠れ、どのマスを選んでいるか分かりにくい。上の帯のボタン（と F2 キー）で、編集する画面を**真上から見た四角いマス目**に切り替える。どの道具もそのまま使える。

## 1. さわってよいファイル
```scope
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/top_view.gd
allow: prototypes/09_strategy/scripts/editor/top_view.gd.uid
allow: prototypes/09_strategy/scripts/editor/map_overlay.gd
allow: prototypes/09_strategy/scripts/editor/tool_object.gd
allow: prototypes/09_strategy/scripts/editor/panel_map.gd
allow: prototypes/09_strategy/tests/editor_top_view.gd
allow: prototypes/09_strategy/tests/editor_top_view.gd.uid
deny: prototypes/09_strategy/scripts/battle_view.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```

## 2. 画面の位置の計算を 1 か所にまとめる（editor_main.gd）
- `var view_mode := "iso"`（`"iso"` 斜め／`"top"` 真上）。`const TOP_CELL := 16`（真上の画面の 1 マスの大きさ、px）。
- `func to_screen(x: float, y: float, h: float) -> Vector2`：iso なら `view.world(x, y, h)`、top なら `Vector2(x, y) * TOP_CELL`（高さは使わない）。
- `func to_map(p: Vector2) -> Vector2`：iso なら今の計算（`view.screen_to_map` と、今のマウスの下のマスを求める計算）と同じ、top なら `p / TOP_CELL`。
- `func corners(c: Vector2i) -> PackedFloat32Array`：iso なら `view.renderer.corners_of(c)`、top なら `[0, 0, 0, 0]`。
- `scripts/editor/` の中で `view.world(`・`view.screen_to_map(`・`renderer.corners_of(` を使っている所（editor_main.gd・map_overlay.gd・tool_object.gd・panel_map.gd。全部で 14 か所ほど）を、全部この 3 つに置き換える。置き換えた場所の一覧を報告書に書く。iso のときの結果は今と**全く同じ**にする。

## 3. 切り替え
- `func set_view_mode(m: String) -> void`：`"iso"` か `"top"` 以外は何もしない。切り替える前に、画面の真ん中のマス `to_map(camera.position)` を覚え、切り替えた後に `camera.position = to_screen(そのマス)` にする（同じ場所を見たまま切り替わる）。
- top のとき：`view`（BattleView）を隠し、`TopView`（下の 4 章）を出す。iso に戻すと逆。
- 上の帯に「真上」ボタン（トグル。押すと top、もう一度で iso）。F2 キーでも切り替える。地図を開き直しても `view_mode` はそのまま。

## 4. 真上の画面（`scripts/editor/top_view.gd`、新規、`extends Node2D`）
- `var editor`。`_draw()` で、画面に見えている範囲のマスだけを描く（地図全部を毎回描かない。見えている範囲は `to_map` で画面の四隅から求める）。
- **マスの色**：その地形の `color`（`editor.data["terrains"][id]["color"]`）に、陰影 `shade` を掛ける（r・g・b にそれぞれ掛けて 0〜1 に切り詰める。a は 1）。
  - `static func shade(map, c: Vector2i) -> float`：`dx = h(x+1, y) - h(x-1, y)`、`dy = h(x, y+1) - h(x, y-1)`（地図の外のマスは c 自身の高さを使う）。`clampf(1.0 + 0.025 * (dx + dy), 0.6, 1.4)`。（ゲームのカメラは +x・+y の側から見ているので、そちらを向いた斜面が明るくなる。斜めの画面と明るい面がそろう）
  - `static func cell_color(map, terrains: Dictionary, c: Vector2i) -> Color`：上の決まりで色を返す。
- **物**：置かれた物の占めるマス（`map.object_cells(ob)`）の外側を、灰色の線（`Color(0.85, 0.85, 0.85)`、太さ 1）で囲む。足場の物（`map.obj_walk` が 1 のマス）は、そのマスの色を少し明るく（`lightened(0.15)`）する。
- **表示の重ね**（上の帯の「表示」）：今の `map_overlay.gd` の印（高さの色分け・通れない所・崖・守った所・等高線）は、`to_screen` に置き換えれば真上の画面でもそのまま描けるはず。描けることを確かめる。
- **マス目**：「マス目」ボタンが ON なら、マスの境目に細い線（`Color(0, 0, 0, 0.25)`）。
- 地点・区域・効果範囲・配置区域・ブラシの下見（今 `draw_markers`・`draw_overlays`・道具の `draw_preview` で描いているもの）も `to_screen` 経由なので、真上の画面でも正しい位置に出るはず。出ることを確かめる。

## 5. 試験で確かめること（`tests/editor_top_view.gd`）
1. 開いた直後は `view_mode == "iso"`。`set_view_mode("x")` は何も変えない。
2. iso のとき、いくつかのマス（地図の四隅と真ん中、高さの違うマスを含めて 5 つ以上）で `to_screen(x, y, h) == view.world(x, y, h)`、`corners(c) == view.renderer.corners_of(c)`（今と同じ）。
3. `set_view_mode("top")`：`view.visible == false`、TopView が見える。`to_screen(3, 4, 99) == Vector2(48, 64)`、`to_map(Vector2(48, 64)) == Vector2(3, 4)`、`corners(c) == [0, 0, 0, 0]`。
4. 切り替えの前後で、画面の真ん中のマス（`to_map(camera.position)` を切り捨てたマス）が同じ（iso→top、top→iso の両方）。
5. `shade`：平らな所は 1.0。`x+1` が 20 高く `x-1` と `y±1` が同じなら `1.5` → 切り詰めて `1.4`。低い方へ向いた所（dx + dy = -12）は `0.7`。地図の端のマスでも落ちない。
6. `cell_color`：草地（grass）の平らなマスは `Color(terrains.grass.color)` と同じ（a は 1）。陰影 1.2 のマスは r・g・b が 1.2 倍（1 で切り詰め）。
7. top のとき、マウスの位置を `to_screen(10.5, 7.5, 0)` に置いてブラシで高さを上げる（`_hover` を計算させてから `_begin_stroke`・`_end_stroke`）と、マス (10, 7) の高さが変わる（真上の画面でも正しいマスを編集できる）。
8. top のとき、守りの道具・地点の道具・配置区域の道具でも、`_hover` が正しいマスになる（3 つ以上の道具で確かめる）。
9. 「表示」の印（等高線・崖・守った所）を ON にして top で描いても落ちない。`map_overlay` の線の数（`clines` など）が iso と top で同じ（形が違うだけで、数は同じはず）。
10. 上の帯に「真上」ボタンがある。押すと top、もう一度で iso。F2 の入力でも切り替わる。
11. `replace_map` で別の地図にしても `view_mode` は top のまま。
12. TASK-036 のモードを全部切り替えても、top のままで落ちない。
13. 最後に ERROR・leaked が出ない。

## 6. 確認の手順
1. `res://tests/editor_top_view.gd` → 失敗 0。
2. `BATCH-04.md` の 3 章の今までの試験を全部と、`tests/editor_modes.gd`。照合値 7 本が変わらない。
3. 谷の地図（`data/maps/valley.json`）と城の地図（`data/maps/castle.json`）を真上の画面にした写真を 1 枚ずつ（等高線と崖を ON）。`docs/codex/reports/TASK-037/` に置く。
4. `python tools/check_scope.py --spec docs/codex/tasks/TASK-037_top-view.md --base origin/codex/TASK-036-modes` → NG 0 件。
5. `git status` がきれい。

## 7. やってはいけないこと
- `battle_view.gd` やゲームの画面を変える。iso のときの見た目や位置を変える。今ある `tests/` のファイルを変える。
