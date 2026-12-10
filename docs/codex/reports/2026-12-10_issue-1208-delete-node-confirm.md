# #1208 場面の削除の確認窓に、場面の名前とIDを出す

## 決めたこと
- 確認窓（「場面を削除」）に **種類・場面名・ID** を出す：「次の場面を削除しますか？ 会話『旧案』 ID：west_old Ctrl+Z で元に戻せます。」。ボタンは「削除する」「やめる」。
- 確定したときは、**確認に出したIDの場面だけ** を消す。確認中に別の場面を選んでも、別の場面は消さない。確認中にイベントが変わった・その場面が最初の場面になった・見つからないときは消さずに知らせる。
- 最初の場面・つながりや選択肢・演出の参照から守る今までの決まりはそのまま。イベント全体の削除や保存の形は変えていない。

## 変えたファイル
- `scripts/strategy/scenario_event_editor.gd`（`_confirm_delete`）
- `tests/editor_event_delete_node_confirm.gd`（新しい試験）

## 試験
editor_event_delete_node_confirm 6/0、editor_event_duplicate 15/0、editor_event_insert_scene 17/0。
editor_cutscene_history 51/1・editor_event_safe_delete 13/1 は本線でも同じ1件が落ちる。
