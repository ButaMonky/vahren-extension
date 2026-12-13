# 作業報告 #1643 #1642 見出し左3個
## 1. まとめ
#1563 第1段階。設定欄のカメラ・グループ制御・クリッピングの表示と入力を再現。
## 2. 結果
実機2.1.21aでカメラとクリッピングは相互解除。鎖だけをオフにした自動バックアップと元の差は group.control=0 の追加のみ。編集41229とは別。316px幅の設定欄で左3個の中央16×18pxの赤成分最大値は初期255/255/144、切替後144/144/255で実機と一致。実機は操作後に見出しとプレビューを元に戻し差分なし。
![開発版の切替後](images/issue-1643-heading-switches.png)
## 3. ファイル
- prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
- prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
- prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
- prototypes/09_strategy/scripts/strategy/cutscene_heading_icon.gd
- prototypes/09_strategy/tests/editor_issue_1643_heading_switches.gd
## 4. 関数
toggle_heading で帯別に切替、_sync_heading で再表示。_prune_preview_tracks と end_edit_session で破棄。
## 5. 試験
非表示・無音で1920×1080と1366×768。新規29、鍵25、メニュー42、設定20、計116件成功。独立レビューで指摘されたカメラ単独解除、削除後に同一IDを復元する場合も追加確認。
## 6. 操作
文字の帯を選び設定欄左上から相対座標 (150,62)、(172,62)、(194,62) を順に押す。編集のクリッピングオブジェクトとカメラ制御の対象も連動。
## 7. 残り
一覧と循環矢印は操作未接続。上のオブジェクトでクリッピングの操作や複数選択時の一括切替は対象外。実機との全画素一致は未達。
## 8. 判断
直接操作枠を持つ種類の主選択だけを対象とし、状態は編集中の場面内だけに保持する。
## 9. 範囲外
合成、カメラ計算、グループ制御の描画、作品保存、C++には変更なし。
