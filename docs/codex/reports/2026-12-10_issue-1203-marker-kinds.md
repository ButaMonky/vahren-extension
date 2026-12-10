# #1203 目印の一覧で、止まる目印と通過する目印を見分ける

## 決めたこと
- 「目印…」の一覧の各行に **［止まる・クリック待ち］** か **［通過］** を文字で入れた（例：`1.000秒　［止まる・クリック待ち］　扉`）。色には頼らない。行の説明（ツールチップ）にも動き方を書いた。
- 並び順・選んだときの移動・名前の変更・保存の形・クリック待ちの動作は変えていない。

## 変えたファイル
- `scripts/strategy/cutscene_editor.gd`（`_refresh_markers`）
- `tests/editor_cutscene_marker_kinds.gd`（同じ時刻・同じ名前の2種類で確かめる新しい試験）

## 試験
editor_cutscene_marker_kinds 5/0、editor_cutscene_markers 27/0（前後移動・名前変更）、editor_cutscene_stop_markers 11/0、editor_cutscene_toolbar 22/0。
