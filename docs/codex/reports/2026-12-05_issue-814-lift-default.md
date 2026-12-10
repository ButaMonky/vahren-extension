# #814 物の「浮かせる」の既定が 30 に見えて、置いた物が浮くと思わせる

- 担当：Claude ／ 起点：d7f82e0 ／ ブランチ：claude/object-float-default

## 調べて分かったこと
- 「浮かせる」のチェックが切れている時でも、数の欄に（使わない）30（60px）を出していた。チェックが切れていれば実際には浮かない（make_object は place_lift が 0 以下なら lift を入れない）が、見た目で浮くと思わせる。
- 置く高さ（place_lift）は一度入れると、別の地図を開いても残っていた。

## 直したこと
- チェックが切れている時は、数の欄を 0・「（地面に置く）」にして触れない。
- チェックを入れると、物の定義の高さ（無ければ 30）から始める。切ると 0 に戻す。
- 別の地図を開いたら（_open_dict）、置く高さを「物の定義のまま」（-1）に戻す。
- 定義で浮く物（アドバルーンなど）は、今までどおりチェック入り・定義の高さで出る。

## まだの所
- 置く前の見本に、浮いていることを影や線で示す（Issue の後半）。見本の絵を描く所（object_placement_preview.gd）を触るので別にする。

## 試験
- 新規 `tests/editor_lift_default.gd`（xvfb）：7/0。
- 既存：`editor_lift` 12/0、`editor_object_ops` 33/0、`editor_object_visibility` 10/0、`editor_prefab_stacked_parts` 9/0。
