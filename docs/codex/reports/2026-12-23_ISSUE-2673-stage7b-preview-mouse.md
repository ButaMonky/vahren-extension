# #2673 段階7b 報告：下見の「マウスを試す」

- 仕様書：docs/codex/tasks/ISSUE-2673-stage7-mouse-input.md（7b・4.4。決めごと8 A：切替が入の時だけ下見にマウスを渡す）
- 変更：`cutscene_preview_row.gd`（3行）、`cutscene_editor.gd`（1行。虫眼鏡の attach の直後に受け皿を舞台へ付ける）
- 新規：`cutscene_preview_mouse.gd`（透明な受け皿と切替 `StoryMouseTry`）、試験 `tests/cutscene_script_s7_input_preview.gd`

## できたこと
- 下見の操作列に「マウスを試す」の切替。入の間だけ、下見の上のマウスの位置とボタンが台本の `input.mouse()` などに届く
- 入の間は写しが変わった時だけ `board._render_time()` で描き直す（一時停止中も追う）。ホイールは虫眼鏡へ渡す
- 切の時は決まった値（中央・押していない）で、受け皿は隠れていて今までの下見の操作を一切取らない
- 別の場面を開いた時・編集画面を隠した時は切に戻る。切替は保存しない（保存形式は不変）

## 制限・補足
- 入の間は下見の上の物の選択・ドラッグ・中ドラッグの画面移動が効かない（仕様どおり）
- 右ボタンは受け皿の `_input` で受ける（右クリックのメニューとカメラの右ドラッグが先に取るため）。下見の外の右クリックは今までどおり
- 時刻0に戻った時（終わりから再生し直した時も）回数を消す
- Alt+左クリックを右にする設定が入なら、下見の Alt+左は右として届く

## 試験（Godot 4.7.2、Linux xvfb、opengl3。leaked・SCRIPT ERROR なし）
- s7_input_preview（新規）30/0（画素・写しの値・取り消し履歴）
- 回帰：s7 values 39・game 55、s6 の全部、s5 の6本、control_api 160、window_roundtrip 876、filter_objects 2173、camera_panel 51、object_guide 31、preview_lens 476、選択画面の2本：失敗 0
- 次の9本は 7b なしでも同じ失敗：bench_coalition_battle_render、editor_cutscene_audio_mix、camera_path、property_panel、toolbar、track_audition、editor_issue_1642_appearance、1646_preview_context、1645_frame_buffer_composite
- 独立レビュー：承認（小さい指摘3点は任意）
