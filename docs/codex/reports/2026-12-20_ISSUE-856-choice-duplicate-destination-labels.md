# 作業報告：ISSUE-856 選択肢にある同名の行き先

- 作業：3番、2026-12-20 JST、Windowsの独立作業コピー
- ブランチ：codex/856-choice-duplicate-destination-labels（元 prototypes-02-09、c1763afd7d1c1fa9cc1f7a177ed5d2e47c085c92）
- 仕様：docs/codex/tasks/ISSUE-856-choice-duplicate-destination-labels.md
- 管理記録：#856 comment-7881644912、#228 comment-7881645071。取り込みは担当外。

## 1. まとめ
［選んだ先］で種類も場面名も同じ候補に限り、表示の先頭へ場面IDを添える。狭い画面でも確定後に東西を区別できる。選択されるID・選択肢の本文とLua値、ゲーム内の遷移は従来のまま。

## 2. 範囲と変更
- 製品：prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd。選択肢の行き先だけ、表示文字の重複を検出する。共通のリンク、章選択、入れ子 #1182、再生・保存形式は変更なし。公開関数の追加なし。
- 試験：prototypes/09_strategy/tests/acceptance/author_choice_duplicate_destination_labels.gd。合成イベントと自作PNGだけを用い、元データや画像を同梱しない。
- 別管理仕様コミット 6d77a45 から製品差分を検査：OK 2、NG 0。

## 3. 診断結果
- Windows Godot 4.7.2、AMD OpenGL Compatibility、1280×720。通常［イベントを作る］→［選んだ先］を開く。物理マウスでなく実ウィジェットの信号を使用。
- 変更前18成功・2失敗（候補の表示と閉じた欄の先頭100px）。変更後20成功・0失敗、終了0。共通の長い題名は残り、先頭の east / west が異なる。異種同名と一意名は元の表示。通常の再生画面で東／西／第三に到達し、編集辞書は next の選択内容以外同一。
- 既存 editor_cutscene_choice_play.gd（ヘッドレス）：起点と変更後とも30成功・失敗0、終了0。終了時のDummy RID、ObjectDB等のメッセージは起点・変更後で同一。
- 本線取り込み、ユーザーPCへの上書き、OS物理操作、旧セーブは未実施。

## 4. 手で確かめる方法
1. イベントに同じ種類・同じ題名でIDの異なる2場面と、別名の第三場面を置く。
2. 選択肢の［選んだ先］を開き、同名の2場面だけ先頭のIDが違うことを確認する。
3. 東／西を順に確定し、選択欄の表示と下見での行き先を確認する。

## 5. コミット
- 6d77a45 許可範囲の仕様
- 298f51b 製品と再現試験

