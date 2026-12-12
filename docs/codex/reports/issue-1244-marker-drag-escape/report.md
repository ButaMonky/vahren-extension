# #1244 演出タイムライン：目印のドラッグ中に Esc で取り消す

## 原因
タイムラインの Esc の処理（#1222）は帯のドラッグ（`_band_id`）だけを見ていた。目印のドラッグ（`marker_drag`）は Esc を無視し、ボタンを離すと `_move_marker()` で移動が確定していた。

## 修正
- `cutscene_editor.gd` のタイムライン `_gui_input()` に、目印のドラッグ中の Esc を足した。`_cancel_marker_drag_by_escape()` が `marker_drag` を消し、つかむ前の再生位置（`_marker_drag_view.time`）へ戻す。台本と履歴には触れない。
- 帯の Esc（#1222）、再読込などで使う `cancel_marker_drag()` は変えていない。保存形式は変更なし。

## 試験
- 新規 `tests/editor_cutscene_marker_drag_escape.gd`：成功9・失敗0（Esc で目印は2秒のまま・履歴不変・再生位置が戻る、Esc なしは従来どおり確定・Undo で戻る、帯の Esc も維持）。修正前は失敗4。
- `editor_cutscene_band_drag_escape`：成功8・失敗0。
- 未確認：実機の画面とマウスでの操作（入力イベントを直接送る試験）。
