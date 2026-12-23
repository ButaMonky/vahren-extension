# #1116 顔のキーをまとめて打つ（2026-12-24）

## やったこと
- 新規 `cutscene_face_keys.gd`（キーの計算と小さな窓）。`cutscene_editor.gd` は読み込みとボタンの呼び出しの2行だけ。
- 立ち絵の設定欄の「名前付きの表情」の上に「顔のキーをまとめて打つ…」を置いた。帯の外・ロック中・骨の無い絵では理由を出して止める。
- 保存の形は変えていない（今の `keys` に足すだけ）。

## 仕様の読み方で決めた所
- 「動き `clip`」の選択肢は `expression_motion_options`（素材の動きの一覧）から取った。
- 視線・まばたき・口の開き・作者の表情項目は、0〜100% の位置（`*_progress`）だけを打つ。どの動きを使うか（`*_motion`）は今の欄で選ぶ。動きが未指定の間は、キーを打っても見た目は変わらない。
- `expression_motion`・`expression_progress` は仕様の一覧に無いので出していない。
- 視線・まばたき・口の開きの行は、素材に動きが1つも無ければ出さない。

## 試験（成功/失敗）
- check_cutscene_face_keys 7/0
- editor_cutscene_face_keys 30/0
- editor_composite_outline 14/0
- editor_named_portrait_expressions 36/0
- check_portrait_expression_axes 26/0
- check_named_portrait_expression_controls 25/0
- check_portrait_expression 10/0
- editor_expression_bone_emitter 34/0
- editor_cutscene_key_tools 25/1（`cutscene_editor.gd` を変更前に戻しても同じ失敗）
- editor_issue_1563_expressions 95/6（同上、同じ6件）

`tools/run_tests.ps1` の全部と、画面の画像は今回は行っていない（指示の範囲外）。

レビュー対応：動きが未指定の「進み具合」の行は選べないようにして理由を出す。窓を開くと再生を止める。値は0〜100に収める。編集画面の試験は31/0。tools/run_tests.ps1 の全部と操作画面の画像は、この環境（PowerShell なし）では未実施。
