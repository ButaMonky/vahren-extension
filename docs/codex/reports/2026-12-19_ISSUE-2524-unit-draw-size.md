# #2524 ユニットの描く大きさ（原作の w・h）

## 変えたこと
- `scripts/battle_view.gd`：`unit_draw_geometry(chip, 絵の大きさ, 足元)` を追加。兵種の `chip` に `draw_w`・`draw_h` があれば、絵をその大きさに伸び縮みして描き、足元の点も同じ割合で動かす。`_build_atlas` で大きさが違う兵種だけ別の種類（kind）を作る（同じ絵・同じ大きさは使い回す）。
- 当たりの大きさ・選択の枠・体の中心（chip の w・h）は変えない。描く大きさだけ。
- 書いていない兵種は今までと同じ種類を使うので見た目は変わらない。

## 元
作者 PC で Dot が足した未保存の変更（控え：プロジェクトファイル reports/dot/2026-12-19_dot_pc_uncommitted.diff）のうち描く大きさの部分を、日本語の説明と試験を付けて取り出した。変換ツール側は原作の dat の w・h を draw_w・draw_h に書き出す（作者 PC の tools、リポジトリ外）。

## 試験
- 新規 `tests/check_issue_2524_unit_draw_size.gd`：5 成功 / 0 失敗
- `check_issue_1845_atlas_size`：3/0、`check_issue_1849_atlas_width`：5/0、`check_issue_1787_battle_view_smalls`：28/0、`check_classic_ring_view`：失敗 0

## 残り
- 体の中心・選択の枠・HP の帯を描く大きさに合わせるかは、原作で確かめてから別に決める。
