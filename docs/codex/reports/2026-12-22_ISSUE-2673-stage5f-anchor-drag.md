# #2673 段階5f 報告：setanchor の点を下見に出してドラッグで動かす

- 仕様書：docs/codex/tasks/ISSUE-2673-stage5-header-anchor.md（5f、3.7。9章の10点は作者の決定ですべて A）
- 新規：`cutscene_script_anchor_guide.gd`（点の表示と操作）、試験 `tests/cutscene_script_s5_anchor_drag.gd`
- 変更：`cutscene_editor.gd`（呼び出しの7行だけ。別の作業 PR #2738 が触る `_new_track`・`_stage_psd_layers` とは重ならない）

## できたこと
- 下見に setanchor の点（線・輪・mesh・色・small・screen・snap/target を含む）を出し、ドラッグで `script_values` に保存する
- 点の無い所の入力は下の操作枠へ通す（物の移動・右クリック・ホイールはそのまま）
- 保存は 5c の書き込み（上限・施錠の守り）を使う。ドラッグ1回で履歴1件、離した時に右パネルの欄を作り直す
- 再生中、「直接操作」が切、施錠、アンカー固定、非表示の帯では点を出さない
- ドラッグ量と吸い付き先は、押した瞬間の位置で計算する（点の値で物を動かす文でも値が暴走しない）

## 仕様に無いので決めたこと
- つまみの点はつまみの刻みに丸め、表の点は小数第2位まで保存
- `small` の点は当たりの半径 5px（通常は 8px）
- 施錠した帯では点そのものを出さない

## 作者に知らせる点
- 点は 3.7 のとおり「スクリプトが変えた後の物」が基準で、拡大率も掛かる（`obj.drawpoly` の座標と一致）。今の `obj.ox` 系のずらしには拡大率が掛からないので、拡大した物や `obj.ox = pos[1]` の形では、点がマウスの移動量と同じには動かない（例：マウス 80px に点 160px）。AviUtl2 との一致は未確認。困る場合は後で合わせる

## 試験（Godot 4.7.2、Linux xvfb。leaked・SCRIPT ERROR なし）
- s5_anchor_drag（新規）39/0（点と印の画素の一致、虫眼鏡を掛けた状態、吸い付き、取り消し）
- s5_anchor 45/0、s5_panel_more 162/0、s5_panel 123/0、s5_header 83/0、s5_values 50/0、control_api 160/0、control_draw 30/0、object_motion_effects 237/0、window_roundtrip 876/0
- 下見の操作：object_guide 31/0、1563_preview_anchors 57/0、1645_preview_lock 32/0、1646 の5本は失敗 0
- 既存の失敗（変更前と同数。レビューで HEAD 版と比べて確認）：1645_effect_context 38/2、1650_preview_solid_contrast 427/32、1643_anchor_lock 23/2、cutscene_property_panel 44/15
- 独立レビュー：要修正1件（点で物が動く文で吸い付き先がずれる）を直して試験を追加
