# #2673 段階6e 報告：obj.computeshader

- 仕様書：docs/codex/tasks/ISSUE-2673-stage6-shader-audio.md（6e。決定2 A：1画素ずつの形に直せる物なら動かす）
- 変更：`cutscene_script_control.gd`
- 新規：試験 `tests/cutscene_script_s6_compute.gd`

## できたこと
- `obj.computeshader(名前, 出力, 入力, 定数, 数X, 数Y, 数Z, sampler)`。同じ名前の `shader@`（1画素ずつの Godot の書き方）があれば、pixelshader と同じ道で掛ける
- pixelshader の本体を共通にしたので、守り（設定の切、固まった記録、翻訳数、1 コマの合計、出力 4096、uniform 64、1 回の文で pixelshader と合わせて 16 回、テキストの中では無効）が同じに効く
- 同じ名前の `shader@` が無い時（HLSL だけ・無い名前）は false を返し、「compute は1画素ずつの shader@ に書き直してください」を物ごとに1回知らせる。設定が切の時は知らせない
- RenderingDevice の compute は使わない（opengl3 で動かないため）

## 決めたこと
- 合成は copy、数X〜Z は読み飛ばす。出力が表なら1つ目だけ、空の表は false

## 試験（Godot 4.7.2、Linux xvfb、opengl3。leaked・SCRIPT ERROR なし）
- s6_compute（新規）167/0（再生・下見の実際の画素、守り、書き直しの知らせ）
- s6_shader_render 182/0、s6_shader_guard 132/0、s6_shader_check 272/0、s6_audio 94/0、s6_require 88/0、control_api 160/0、control_draw 30/0、object_motion_effects 237/0、s3・s4 の全部：失敗 0
- 試験はわざと翻訳を失敗させるので `ERROR: Shader compilation failed.` が出る（想定どおり）
- 独立レビュー：本体は承認。試験の抜け（知らせを確かめていない）を足した
