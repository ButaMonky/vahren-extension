# 作業報告 #1611 カットシーンの選択項目の絵を持ち運ぶ
## 1. まとめ
選択画面の絵が作者の場所を指したまま配布されていた。
項目IDごとに素材を集め、戦闘側でも同じ項目のパスを変換する。
元の場所を使えない状態で両方の描画を確認した。
## 2. 仕様の項目ごとの結果
#1563 項目3、4、5。絵なしの項目を除外し、同一PNGを使う別項目も一つずつ修復できた。
## 3. 変えた・作ったファイル
- prototypes/09_strategy/scripts/strategy/scenario_assets.gd
- prototypes/09_strategy/scripts/battle_cutscene.gd
- prototypes/09_strategy/scripts/strategy/cutscene_choice.gd
- prototypes/09_strategy/tests/check_issue_1611_choice_image.gd
- docs/codex/tasks/ISSUE-1611-choice-image.md
- 本報告
## 4. 増やした関数（ほかから呼べるもの）
cutscene_choice.gd の image_items は画像指定のある項目を返す。
## 5. 実行した試験と結果
Godot 4.7.2 --audio-driver Dummy --resolution 1920x1080 --script res://tests/check_issue_1611_choice_image.gd。変更前は相対化・戦闘用変換・移設先照合で3件失敗。修正後ヘッドレス15件成功。隔離画面で VAHREN_CHOICE_IMAGE_CAPTURE を指定し19件成功。共通キャンバスに配布版と戦闘用コピーを順に描画し各2か所の色を検査。独立レビュー指摘なし。
## 6. 手で確かめる方法（ユーザー向け）
選択項目の絵にPNGを指定し作品を書き出す。別の場所で開き、元画像がなくても選択肢に絵が出ることを確認。片方だけ修復して保存し直す。
## 7. 分かっている問題・やり残し
戦闘用コピーは共通キャンバスで確認。実戦からの呼出操作、物理マウスは未確認。
## 8. 聞きたいこと（自分が判断した所）
既存の項目IDで使用箇所を識別。分岐や画面は変更しない。
## 9. 気づいたこと（仕様の外。手は付けていない）
#1610 は役割分担の相談中で本変更には含めていない。
## 10. コミットの一覧
codex/1611-choice-image 基点8be356d0、bc2f12a4 範囲、f6df1f42 実装・試験。
