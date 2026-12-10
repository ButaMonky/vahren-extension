# #1216 演出の再生位置を数字で入力して移る

## 決めたこと
- 再生の操作欄（時刻の表示の右）に入力欄 **「移動：秒 / 757f」** を足した。Enter で移る。
  - `12.5` … 12.5秒　`757f`（または `757コマ`）… 先頭から757コマ目（60コマ＝1秒、先頭は0）　`12:37` … 12秒と37コマ
  - 表示用に丸めた数字ではなく、入力した値からそのまま位置を決める。
- 読めない値・場面の長さより後・コマが60以上は、理由を出して位置を変えない（入力した文字も残す）。
- 移ったら、拡大率は変えずに移動先が見える所までタイムラインを送る。再生中なら一時停止する。帯の選択・作品・履歴は変えない。クリック待ちの扱いは `seek()` の今までどおり。

## 変えたファイル
- `scripts/strategy/cutscene_editor.gd`（`seek_text()` と入力欄）
- `tests/editor_cutscene_seek_number.gd`（新しい試験）

## 試験
editor_cutscene_seek_number 12/0、editor_cutscene_toolbar 22/0（操作帯が画面に収まる）、editor_cutscene_timeline_pointer 18/0、editor_cutscene_stop_markers 11/0、editor_cutscene_message 48/0。editor_cutscene_history 51/1 は本線でも同じ。
