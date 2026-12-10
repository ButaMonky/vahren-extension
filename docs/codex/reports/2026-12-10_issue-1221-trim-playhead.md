# #1221 選んだ帯を再生位置で切り詰める

## 決めたこと
- 「分割」の隣に **［開始をここに］［終了をここに］** を足した。選んだ帯の、再生位置より前（または後）を一度で取り除く。
- 中身は今の「分割」（`Cuts.split_track`）で前後に分け、残す側に元のIDを戻す形。残る範囲のキーと見た目は分割と同じく保つ。他の帯・クリック待ち・場面の尺・再生位置は変えない。取り消し1回で戻る。
- **今は字幕の帯だけ**（合格条件どおり）。音・入れ子の演出は読み出し位置の確認が要るので、押せない理由を出す。帯の外・端から0.01秒以内・鍵をかけた帯も理由を出して押せない。分割とドラッグはそのまま。

## 変えたファイル
- `scripts/strategy/cutscene_editor.gd`
- `tests/editor_cutscene_trim_playhead.gd`（新しい試験）

## 試験
editor_cutscene_trim_playhead 9/0、editor_cutscene_trim 26/0、editor_cutscene_toolbar 22/0（操作帯が画面に収まる）、editor_cutscene_layer_rows 19/0、editor_cutscene_key_tools 26/0。editor_cutscene_history 51/1 は本線でも同じ。
