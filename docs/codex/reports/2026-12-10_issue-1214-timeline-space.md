# #1214 演出タイムラインを選んだまま Space で再生・一時停止

## 決めたこと
- タイムライン（または項目のキーの表）にフォーカスがあるとき、修飾なしの Space で「▶ 再生／Ⅱ 一時停止」ボタンと同じ処理を1回する。クリック待ちで止まっているときは、ボタンと同じく「続ける」になる。
- 長押し（キーの繰り返し）では連打しない。文字の入力欄（LineEdit・TextEdit）・ほかのパネル・Ctrl/Alt/Shift つきの Space は今までどおり。再生ボタンが押せないときは何もしない。
- 再生ボタンの説明に「タイムラインを選んでいる間は Space でも切り替えられます。」を足した。
- PgUp/PgDn の1コマ送りは変えていない。

## 変えたファイル
- `scripts/strategy/cutscene_editor.gd`
- `tests/editor_cutscene_toolbar.gd`（Space の3項目を追加）

## 試験
editor_cutscene_toolbar 22/0、editor_cutscene_stop_markers 11/0、editor_cutscene_track_audition 29/0、editor_cutscene_message 48/0、editor_cutscene_trim 26/0、editor_cutscene_waveform 17/0、editor_cutscene_compositions 32/0 ほか。
editor_cutscene_audio_pan 18/1・editor_cutscene_motion_trails 28/1 は本線でも同じく落ちる。
