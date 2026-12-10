# #1206 演出タイムラインを一操作で場面全体の表示に戻す

## 決めたこと
- タイムラインの操作帯（「分割」「目印…」の並び）に **［全体］** を足した。押すと横の表示だけを0秒〜最後に戻す。
- 再生位置・選んだ帯やキー・開いた行・縦の位置・作品・編集の履歴は変えない。Ctrl＋ホイールの拡大縮小・横移動・PgUp/PgDn は今までどおり。

## 変えたファイル
- `scripts/strategy/cutscene_editor.gd`（Timeline の `fit_view()` とボタン）
- `tests/editor_cutscene_timeline_fit.gd`（20秒と180秒の場面で確かめる）

## 試験
editor_cutscene_timeline_fit 10/0、editor_cutscene_toolbar 22/0（操作帯が画面の幅に収まる）、editor_cutscene_timeline_pointer 18/0、editor_cutscene_layer_rows 19/0、editor_cutscene_markers 27/0。
