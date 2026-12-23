# #2673 段階6f 報告：スクリプト(シーンチェンジ)

- 仕様書：docs/codex/tasks/ISSUE-2673-stage6-shader-audio.md（6f。決定8 A：追加の一覧のシーンチェンジの仲間に足す）
- 変更：`cutscene_filter_fields.gd`、`cutscene_object_catalog.json`、`cutscene_blank_menu.json`、`cutscene_script_effects.gd`（obj.effect から呼べない一覧）、`cutscene_sample.gd`、`cutscene_object_filter_chain.gd`、`cutscene_script_control.gd`、`cutscene_canvas.gd`（4 行。前の場面の子画面に効果がある時だけ働く）
- 新規：試験 `tests/cutscene_script_s6_scene.gd`
- 既存の試験の期待の変更（下に理由）：`editor_issue_1645_filter_objects.gd`、`editor_issue_1645_object_catalog.gd`

## できたこと
- 場面切替の帯の新しい種類「スクリプト(シーンチェンジ)」。文と頭書きの欄（段階5）が使える
- 文の中では `obj` が前の場面、`framebuffer` が後の場面。後の場面を下地にして描く
- 描く前の `obj.effect` は前の場面に掛かる。何も描かなければ、最後の `obj.ox`・`zoom`・`alpha`・`rz` などで前の場面を1回描く
- 文の誤り・終わらない文は後の場面を出し、同じ知らせは1回。命令数の上限と 6d のシェーダーの守りも同じに効く
- 保存形式は帯の種類が増えるだけ

## 制限
- `obj` と画面は場面の解像度によらず 1920×1080
- `obj.aspect`・`sx`・`sy`・`cx`・`cy`、`setoption("blend")`、`load("layer")` は効かない（`load("layer")` は true を返しても絵が渡らない）。`obj.drawpoly` には最後の `obj.ox`・`alpha` を掛けない

## 既存の試験の期待を変えた理由（architect 役の判断）
- 項目を1つ足すと、実機の一覧と照合する試験2本が落ちる（仕様の 6f 試験0）
- 作者の決定 A（一覧に足す）から必ず起きる変化なので、実機の 149 行・50 項目の照合は今までどおり残し、自前の項目だけを照合から外して別に確かめる形に直した（実機との一致の意味は変えていない）。並びは「出力5行の後に自前の項目」と固定で確かめる

## 試験（Godot 4.7.2、Linux xvfb、opengl3。leaked・SCRIPT ERROR なし）
- s6_scene（新規）133/0（再生と下見の実際の画素、保存と読込、右の欄、終わらない文、一覧の位置）
- editor_issue_1645_filter_objects 2173/0、editor_issue_1645_object_catalog 37/0
- s6 の全部、control_api 160、control_draw 30、object_motion_effects 237、s2〜s5 の全部、scene_change_render 259、filter_objects_render 54、window_roundtrip 876、blank_menu 89：失敗 0
- editor_cutscene_layer_rows の 5 件は変更前でも同じ失敗
- 独立レビュー：要修正（試験の弱さ3点）を直した。PR #2751 とは cutscene_sample.gd の別の場所で、文字の上の衝突は起きない見込み
