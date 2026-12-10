# #1220 選んでいる帯の行を一操作で見せる（＋ #1213 のボタン幅の直し）

## 決めたこと
- タイムラインの操作帯に **［選択へ］** を足した。選んでいる帯（主選択）の行が縦のスクロールの外にあるときだけ、その行が見える所まで送る。見えていれば動かさない。選択なし・「帯」表示以外では押せない。
- 行は帯の番号（中のID）で探すので、同じ文字の帯でも取り違えない。選択・再生位置・横の拡大とスクロール・履歴・作品は変えない。自動で追いかける動きは入れていない（合格条件どおり）。

## #1213 の追い込み
- #1213 で上の帯に足した「＋ ここから字幕」の文字が長く、イベントの画面の中（幅が狭い）で上の帯の最小幅が広がり、`editor_cutscene_trim` の波形の画素の確認が1件落ちるようになっていた。ボタンの文字を **「＋字幕」** に縮め（説明に「＋ ここから字幕：再生位置から2秒…」）、元どおり通るようにした。今回の「選択へ」も短い文字にした。

## 変えたファイル
- `scripts/strategy/cutscene_editor.gd`
- `tests/editor_cutscene_reveal_band.gd`（26本の帯で確かめる新しい試験）

## 試験
editor_cutscene_reveal_band 6/0、editor_cutscene_trim 26/0（#1213 後に落ちていたものが戻った）、editor_cutscene_short_caption 8/0、editor_cutscene_toolbar 22/0、editor_cutscene_compositions 32/0、editor_cutscene_waveform 17/0、editor_cutscene_property_panel 27/0、editor_cutscene_track_audition 29/0、editor_cutscene_stop_markers 11/0、editor_cutscene_message 48/0、editor_cutscene_layer_rows 19/0、editor_cutscene_audio_mix 37/0、editor_cutscene_timeline_pointer 18/0、editor_cutscene_key_tools 26/0、editor_cutscene_markers 27/0。
