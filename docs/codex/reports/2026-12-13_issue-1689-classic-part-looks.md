# #1689 の残り：同じ技を2つ目の兵種が持ったときの弾の絵（2026-12-13）

## 何が起きていたか
原作式の技の部品は、技を持つ兵種ごとに C++ へ足される。画面は「技ID#部品名 → 番号」の表（`_classic_ref_index`）から部品の欄を引いていたが、この表は1つ目の番号しか覚えないため、同じ技を2つ目の兵種（別の隊長など）が持つと、その弾は絵・色を引けず、今までの光の線で描かれていた。Lua の `shot{...}`・`skill_part` で足した部品も同じだった。

## 直したこと
- `battle_sim.gd`：部品を C++ へ足すたびに、番号 → 部品の元の欄を `classic_part_looks` に書く（技の登録・Lua の部品の両方）。見た目だけに使い、計算と途中保存には入れない。途中保存から読んだ後の Lua の部品は、Lua が撃ち直したときに埋まる（同じ組は同じ番号が返る）。
- `classic_skill.gd`：`fire_graph` の結果に部品の元の欄（`looks`）を足す。
- `battle_view.gd`：欄が分かった番号だけ見た目を覚える（あとで分かる番号を光の線のまま固めない）。

## 試験
- 新規 `check_classic_part_looks`：成功 11・失敗 0（2つ目の兵種・Lua の部品も色と加算で描く、知らない番号は光の線、欄の有無で計算が変わらない）。
- `check_classic_shot_looks` 44/0、`check_classic_lua` 62/0、`check_classic_multi_skill` 8/0、`check_classic_skill` 157/0、`editor_classic_shot_looks` 15/0。
- 照合値は変わらない：check_strategy hash=9d4e0516a15f36f1、check_determinism CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20。
