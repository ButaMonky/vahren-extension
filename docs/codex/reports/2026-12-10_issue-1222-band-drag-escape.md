# #1222 演出タイムラインの帯のドラッグを Esc でやめる

## 決めたこと
- 帯を動かしている・左右の端を伸ばしている途中（仮のガイドだけが出ている間）に Esc を押すと、ガイドを消してドラッグをやめる。そのあとマウスを離しても、台本・履歴・再生位置は変わらない。
- Esc を押さなければ今までどおり離したときに一度だけ確定し、取り消しもできる。鍵をかけた帯・入力欄・目印のドラッグ・ダイアログの Esc は変えていない（初回の対象外という合格条件どおり）。

## 変えたファイル
- `scripts/strategy/cutscene_editor.gd`（Timeline の `_gui_input`）
- `tests/editor_cutscene_band_drag_escape.gd`（新しい試験）

## 試験
editor_cutscene_band_drag_escape 8/0、editor_cutscene_layer_rows 19/0、editor_cutscene_key_tools 26/0、editor_cutscene_waveform 17/0、editor_cutscene_trim 26/0、editor_cutscene_toolbar 22/0、editor_cutscene_stop_markers 11/0、editor_cutscene_markers 27/0、editor_cutscene_timeline_pointer 18/0。
