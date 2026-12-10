## 概要
場面削除の確認窓が「Ctrl+Z で元に戻せます」と案内していたが、イベント編集には場面単位の元に戻す履歴が無く、戻らないまま保存するとデータが消えた。Issue の合格条件の「対応しない場合は、確認前に取り消せないことを明記する」を採用し、文言を「この削除は Ctrl+Z では元に戻せません。保存する前なら、保存せずに作品を読み込み直すと戻ります。保存すると場面は消えます。」に直した。削除の動作・保存形式は変更なし。

## 試験
- 新規 editor_event_delete_node_undo_notice：成功5・失敗0
- editor_event_delete_node_confirm 成功6、editor_event_duplicate 15、editor_event_insert_scene 17（失敗0）
- editor_event_safe_delete は 13成功・1失敗だが、変更前（prototypes-02-09）でも同じ1件が失敗することを確認済み（イベント丸ごと削除の試験で、本件と無関係）。

## 残し
場面削除を本当に Ctrl+Z で戻す実装は、元に戻す履歴の仕組みを新設する設計判断になるため行っていない（必要なら別 Issue で architect へ）。
