# 作業報告 #1595 カットシーンのイベント設定開閉
## 1. まとめ
カットシーンのイベント設定を最初は畳む。
上部のボタンで必要な時に開ける。
操作列は幅に合わせて折り返す。
## 2. 仕様の項目ごとの結果
A案を実装。場面一覧は残し、通常場面では設定を常時表示。選択・再生時刻を維持。
## 3. 変えた・作ったファイル
- prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
- prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
- prototypes/09_strategy/tests/check_issue_1595_cutscene_layout.gd
- docs/codex/tasks/ISSUE-1595-cutscene-layout.md と本報告
## 4. 増やした関数（ほかから呼べるもの）
なし。
## 5. 実行した試験と結果
Godot 4.7.2 --headless --resolution 1920x1080 --audio-driver Dummy --script res://tests/check_issue_1595_cutscene_layout.gd で13件合格。初回は試験データのイベント開始点が欠落し修正。独立レビューで指摘された上下端の検査も追加し再合格。
隔離デスクトップの実描画で「霧の渡し場」10行目を開閉。右設定幅370、右端1908。畳むと時間軸1204→1606、プレビュー830→1232。
## 6. 手で確かめる方法（ユーザー向け）
演出の字幕を選び、上の「イベント設定」で開閉。選択と時間を保ち右側を編集できること、終了場面では左設定が見えることを確認。
## 7. 分かっている問題・やり残し
実マウス操作、他の解像度は未検証。
## 8. 聞きたいこと（自分が判断した所）
開閉状態は同じ編集画面内で保持し、作品には保存しない。
## 9. 気づいたこと（仕様の外。手は付けていない）
なし。
## 10. コミットの一覧
基点 ebcc487e、3a36d63a 範囲、f707bf6f 実装と試験、3e0fe9c8 上下端検査。codex/1595-cutscene-layout
