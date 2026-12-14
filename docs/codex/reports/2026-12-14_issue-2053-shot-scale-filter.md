# #2053 大きく広げた弾の絵を滑らかに拡大する

## 困っていたこと
原作式の弾の絵を何十倍にも広げる演出で、絵がドットのまま拡大されて四角く粗く見えた。戦闘の絵は全体で「近い点」の拡大（補わない）になっているため。

## 決めたこと（作者と相談）
今回は滑らかに拡大する。補わない拡大も将来選べるようにする。

## 直したこと
- `data/rules.json`：`classic_shot_scale_filter`（smooth＝滑らかに・pixel＝ドットのまま）と `classic_shot_smooth_from`（絵の何倍以上に広げた弾に使うか、既定 2）を足した。
- `scripts/classic_shot_looks.gd`：`SCALE_FILTERS`（しかたの名前 → Godot の拡大の種類）、`configure`（決まりのデータを読む）、`scaled_texture`（広げた倍率がしきい値以上なら、拡大のしかたを付けた包み CanvasTexture を返す。絵ごとに使い回す）。`draw_image` が使う。しかたを足すときは表に1行足すだけ。
- `scripts/battle_view.gd`：戦闘の表示を作るときに `configure` を呼ぶ。
- 小さい弾（2倍未満）は今までどおりドットのまま。

## 確かめたこと
- 新しい試験 `tests/check_issue_2053_shot_scale_filter.gd`：8 成功。
- check_classic_line 19、check_determinism（cb28a9fe94cc8b20 のまま）：成功。
- 手元の移植データで時間停止の技を写し、戦場いっぱいの輪が四角くならず滑らかに広がるのを確かめた。
