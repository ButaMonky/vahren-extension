# #1108 会話の台詞・表情・音声を演出の画面でまとめて編集する（残り：台詞ごとの窓）

## これまでに済んでいたこと（#1126、Codex）
メッセージ窓の帯で、台詞の追加・まとめて入力・時刻の変更、話し手・声・表情・クリック待ち、窓の色と画像、取り消し。Dot が旧データとの混在・移設・F5・完全再起動まで確認済み（Issue のコメント）。
残っていたのは Issue 本文の「**行ごとに窓のスタイルを変える**」だった。

## 今回
- 台詞の編集に **「この台詞だけ窓の見た目を変える（◇）」**。背景色・枠の色・文字色・名前欄の色・窓の画像・話し手の名前（出す／隠す）を、その行だけ変えられる。空欄の項目は帯の窓のまま。
- 保存は行の `style`（変えた項目だけ）。大きさ・位置・文字送りは帯で共通のまま（行ごとに変えると窓がガタつくため）。
- 台詞を動かしても `style` は行についていく。一覧には「◇窓」の印。読めない色や、行では変えない項目は検査で止める。
- 下見とゲーム（同じ `Cuts.sample`）で、その行のあいだだけ窓が変わる。

## 変えたファイル
- `scripts/strategy/cutscene_message.gd`（`LINE_STYLE_KEYS`・`line_settings()`・検査）
- `scripts/strategy/cutscene_sample.gd`（行の窓で描く）
- `scripts/strategy/cutscene_editor.gd`（台詞の編集の欄・一覧の印）
- `tests/editor_cutscene_line_style.gd`（新しい試験）

## 試験
editor_cutscene_line_style 9/0、editor_cutscene_message 48/0、editor_cutscene_caption_style 40/0、editor_cutscene_toolbar 22/0、editor_story_dialogue_controls 40/0、check_battle_cutscene 24/0。editor_cutscene_history 51/1 は本線でも同じ。
