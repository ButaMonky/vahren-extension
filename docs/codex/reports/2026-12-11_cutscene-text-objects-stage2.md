# 演出のクリック待ち（段階②）報告

仕様：docs/codex/tasks/CUTSCENE-TEXT-OBJECTS.md の ②。

## したこと
- 計算側（②a）：text の本文の `<p>`（止まる）・`<<`（`<` そのもの）・`<w秒>`（止まらない間）。時計は目印の stop と `<p>` の両方で止まり、差が1/120秒未満なら1回だけ止める（名前と下見の待ちは目印を優先）。検査：文字の速さ1.0で `<p>` が物の終わり以降なら誤り。
- 画面側（②b）：メッセージ窓の帯（message）・`lines`・`parse_lines`・`captions` の別名を廃止。遊ぶ画面（scenario_event_view.gd）は text の `<p>` で既読・履歴・オート・スキップが動く。台詞の一括入力は text を同じ段に並べる。
- 変換の道具に message → 窓＋text の規則を追加（同梱データに message 帯は0件）。
- 受入試験 #1110（20行の会話）を text 版へ書き直し（同じ20行・声・表情・合格条件）。
- 作品の移行の案内：docs/cutscene-text-migration.md（作者の Windows 検証の提案による）。

## 試験
- 新規 check_cutscene_text_waits 25/25。既存で合格：check_cutscene_clock 13、check_cutscene_markers 19、check_cutscene_text_objects 48、check_battle_cutscene 24、check_battle_dialogue_pause 13、editor_cutscene_stop_markers 11、editor_cutscene_message 50、editor_cutscene_line_style 9、editor_story_dialogue_controls、check_shot_wait_resume_moved_marker、editor_dialogue_timeline_copy 38。
- 仕様の `editor_cutscene_text_waits.gd` は作らず、editor_cutscene_message・editor_story_dialogue_controls・editor_cutscene_stop_markers で、クリックで続き・既読・履歴・オート・窓を隠すを確認した。
- 受入試験 #1110 の2本は、この環境（画面なし・隔離フォルダーと声の原本の用意なし）では最初の環境の確認で止まり、動かせていない（基準ブランチでも同じ）。Windows の描画あり環境での実行が必要。
