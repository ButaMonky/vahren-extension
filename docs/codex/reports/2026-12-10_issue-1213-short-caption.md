# #1213 再生位置から短い字幕の帯を足す

## 決めたこと
- 「トラックを足す」の隣に **［＋ ここから字幕］** を足した。再生位置から2秒の字幕の帯を足して選ぶ（場面の最後を越える分は最後まで。例：20秒の場面で19秒なら19〜20秒）。
- 最後ちょうどで0.01秒も置けないときは、作らずに理由を出す。再生位置は動かさない。取り消し・やり直しは1回ずつ。
- 普通の「トラックを足す」（全尺）はそのまま。初回は字幕だけ（入れ子の演出・音・ドラッグでの取り込みには広げていない）。

## 変えたファイル
- `scripts/strategy/cutscene_editor.gd`（`add_short_caption()` とボタン、`SHORT_CAPTION_LENGTH`）
- `tests/editor_cutscene_short_caption.gd`（新しい試験）

## 試験
editor_cutscene_short_caption 8/0、editor_cutscene_toolbar 22/0、editor_cutscene_property_panel 27/0、editor_cutscene_track_order 14/0、editor_cutscene_caption_style 40/0。editor_cutscene_history 51/1 は本線でも同じ。
