# #2673 段階2a 報告：設定の値と描画リストの記録

- 仕様書：docs/codex/tasks/ISSUE-2673-stage2-script-draw.md（1〜4章、5章 2a。9章は作者決定で 8点とも A）
- 変更：`cutscene_script_control.gd`、`cutscene_object_motion_effects.gd`（enable_camera などを渡す）、`cutscene_canvas.gd`（present と時刻0への巻き戻しで global を空にする）、試験 `tests/cutscene_script_control_api.gd`

## できたこと
- setoption・getoption の本物の値（drawtarget・blend・culling・billboard・sampler・focus_mode・draw_state など）
- draw・drawpoly（引数で1枚・四角形の表・頂点の表、色・法線つき）・load・clearbuffer・copybuffer・effect を、呼んだ順に描画リストとして記録（描くのは 2b 以降）
- Lua から GDScript の関数（Callable）を呼べることを確認（2e の大きさを測る道具に使う）

## 仕様からの違い
- 命令数の上限を 10万 → 30万（draw 4096 回の記録が収まらなかったため。判断6A「足りなければ上げる」。仕様書も直した）
- drawpoly の形は 1〜3 と、色・法線・並びの長さの項目で区別
- load は 2a では記録だけ（figure だけ大きさを出す）

## 独立レビューの指摘と直し
- drawpoly の行の長さ・中身を Lua 側で確かめ、数・文字以外の行や長さの違う行は使わない（大きすぎる表を Godot へ渡さない）
- draw の引数は 8 個までを数に直して記録
- 試験を3件足した（不揃いの行・循環する表・関数の値）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_control_api：成功 160 失敗 0
- cutscene_script_control_draw 30/0、cutscene_object_motion_effects 237/0
- tests/cutscene*.gd 40本：新しい失敗なし（落ちる2本は基準でも同じ：基準画像フォルダーの指定が要る試験、SceneTree でない部品）
