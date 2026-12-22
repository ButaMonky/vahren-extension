# #2673 段階6d 報告：obj.pixelshader と守り

- 仕様書：docs/codex/tasks/ISSUE-2673-stage6-shader-audio.md（6d、3.4。8章の10点は作者の決定ですべて A）
- 変更：`cutscene_script_control.gd`、`cutscene_script_render.gd`、`cutscene_script_shader.gd`、`bridge.gd`（設定の切→入の知らせと `_exit_tree`）、`data/system/settings.json`（`work_shaders`、既定は入）
- 範囲外の変更（理由つき）：`cutscene_canvas.gd`。止めた下見で翻訳を見送った shader を次のコマで掛け直すためと、同じ画面で採り直した時に前の採時の量を数えないため（レビュー指摘の直し）
- 新規：`shaders/cutscene_script_user_copy.gdshader`・`cutscene_script_user_blend.gdshader`、試験 `tests/cutscene_script_s6_shader_render.gd`・`cutscene_script_s6_shader_guard.gd`

## できたこと
- `obj.pixelshader` で 6c の検査を通った shader を実際に掛ける（入力・出力：object・tempbuffer・framebuffer・cache、定数、合成の仕方、sampler）
- 守り：遊ぶ側の設定「シェーダーを動かす」（既定は入、切れる）、固まった時の記録（次の起動で止める。正常終了か画面の更新 60 回で消す）、起動中の翻訳 64 個、1 コマの翻訳 2 個（残りは次のコマ）、1 コマの合計の量、出力 4096、uniform 64 個（仕様に無い追加）
- 半透明の入力は「不透明度を掛けていない色」で渡す（レビュー指摘の直し）
- 翻訳の失敗は目印の uniform で分かる（GPU ドライバー側だけの失敗は分からない）

## 決めたこと・注意
- 出力が framebuffer の時は物の上に重ねる（下の段は消せない）。入力が framebuffer の時、同じ文で先に putpixel した分は読めない
- 1 コマの合計は採時ごとに数える。同じ画面で同じコマに採り直した時は、前の採時の分を外す
- 1920×1080 の上限いっぱいは、GPU の無いこの環境で約 0.7 秒（実機の目安ではない）

## 別件（今回は直していない）
- shader を使わない時、半透明の物が putpixel・drawtarget の tmp 経由で暗くなる（段階2・3 からの扱い。7b5829 が 251f16 になる）。半透明の物に obj.effect を掛ける道にも同じ二重掛けがありそう

## 試験（Godot 4.7.2、Linux xvfb、opengl3。leaked・SCRIPT ERROR なし）
- s6_shader_render（新規）182/0、s6_shader_guard（新規）132/0（実際の画素、半透明、止めた下見、同じコマの採り直し）
- s6_shader_check 272/0、s6_audio 94/0、s6_require 88/0、s3・s4 の全部、control_api・control_draw・object_motion_effects：失敗 0
- 試験はわざと翻訳を失敗させるので `ERROR: Shader compilation failed.` が出る（想定どおり）
- check_issue_1139_runtime_event_audio_settings は変更前の版でも結果が揺れる（レビューで確認、無関係）
- 独立レビュー：要修正3件を直し、再レビューの要修正1件（同じコマに違う時刻を何度も採ると二重に数える）も直して試験を追加
