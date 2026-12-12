# Issue #1436 勝ち条件の続き 段階②占領の表示・③a 物の名前の欄

- ブランチ：claude/project-thread-3c1jb4（起点 5abb4375）
- 担当：implementer（実装）、reviewer（独立レビュー：承認）、親（報告・PR）

## したこと
- 戦闘画面の上の文字に、進みのある占領・確保を1行ずつ出す：「「本丸」占領中 12/30秒（攻め側）」、取るは「確保中」。勝ち条件が無い・進みが0なら何も出さない。
- 地図エディターの物の名前の欄：見出し「名前（イベント・勝ち条件で使う）」、例「例：北の門（空欄でも可）」。動きは不変。
- 作品の検査の誤りの文を、倒す・壊す・取る・占領のどれにも合う文に。

## 試験
- 新規 render_battle_objectives 7/0、editor_object_name_label 6/0（名前の欄はクリック・文字キー・Enter を本物の入力で。物の選択だけは既存機能なので直接設定）。
- check_battle_objectives_2、check_battle_objectives、check_battle_keys、check_battle_rewind_lua、check_battle_timeout、check_battle_dialogue_pause、editor_object_event_name、editor_objects、check_strategy_authoring：失敗0。

## 残り
- ③b 勝ち条件の欄の作り直し（strategy_map_editor.gd に触るので、Codex のイベントエディター作業の後）。
