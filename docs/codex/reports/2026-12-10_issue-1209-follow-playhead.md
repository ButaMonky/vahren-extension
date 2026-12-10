# #1209 拡大したまま再生するとき、再生線を追う

## 決めたこと
- タイムラインの操作帯に **「追従」**（チェック、既定オン）を足した。再生中に再生線が横の表示の外へ出たら、拡大率はそのままで、再生線が左寄り（表示の1割の位置）に来るよう横に送る。縦のスクロールは変えない。
- **作者の操作を奪わない**：再生中にホイールで横に動かしたら、その再生のあいだは追わない。次に再生を始めると、また追う。
- 一時停止中・クリック待ちで止まっている間は動かない（再生が進んでいるときだけ追う）。
- チェックを外すと、今までどおり表示を固定する。再生時刻・待ち・選択・履歴・作品は変えない。

## 変えたファイル
- `scripts/strategy/cutscene_editor.gd`
- `tests/editor_cutscene_follow_playhead.gd`（20秒の場面を冒頭3秒未満に拡大して確かめる新しい試験）

## 試験
editor_cutscene_follow_playhead 9/0、editor_cutscene_trim 26/0、editor_cutscene_toolbar 22/0、editor_cutscene_timeline_pointer 18/0、editor_cutscene_stop_markers 11/0、editor_cutscene_track_audition 29/0、editor_cutscene_message 48/0、editor_cutscene_compositions 32/0、editor_cutscene_timeline_fit 10/0。
