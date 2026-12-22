# #2673 段階5a 報告：スクリプトの頭書きの読み手

- 仕様書：docs/codex/tasks/ISSUE-2673-stage5-header-anchor.md（新規。5a、3章。9章の10点は作者の決定ですべて A）
- 新規：`cutscene_script_header.gd`（頭書きの読み手）、試験 `tests/cutscene_script_s5_header.gd`
- 変更：`cutscene_script_control.gd`（頭書きを読む所を新しい読み手に任せる）

## できたこと
- `--track@`・`--check@`・`--color@`・`--colorlist@`・`--file@`・`--folder@`・`--select@`・`--value@`・`--string@`・`--text@`・`--font@`・`--figure@`・`--group`・`--hide@`・`--param` と、古い書き方（`--track0:`〜、`--check0:`〜、`--color:`、`--file:`、`--dialog:`）を項目の一覧として読む
- `@名前` で複数登録された文を区切りごとに分ける（区切りごとに値を持つ形。5a では最初の区切りが動く）
- Lua に渡す型を項目の型に合わせる（JSON を読み戻した後も整数・真偽が崩れない）
- 64 KiB・128 項目・表の深さ 8 までの上限

## 動きの変化（意図したもの）
- `--select@` の既定を省くと最初の選択肢、`--color@` の既定 nil はそのまま nil、`--dialog:` の `local` 付きが読める、今まで読まなかった書き方には既定値が入る
- `--check@` の既定が 0/1 以外の数なら 1 にそろえる（以前はそのまま渡していた）
- `--dialog:` の読めない色（`色/col,c=abc`）は nil でなく 0（黒）、図形（`図形/fig,f=四角形`）は nil でなく "四角形"
- 推測で決めた所：最小・最大が読めない時は ±100000、色の一覧は16色まで、`--group:` の開閉を省くと開いた状態

## 注意（この段階だけの状態）
- 右パネルの欄はまだ出ない（5c・5d）。値の保存と区切りの選択は 5b

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s5_header（新規）：成功 82 失敗 0（AviUtl2 付属の文を /tmp で読ませてもエラーなし。付属の文はリポジトリに入れていない）
- control_api 160/0、control_draw 30/0、cutscene_object_motion_effects 237/0、段階2〜4 の試験 20 本：失敗 0
- 独立レビュー：指摘（`--dialog:` の項目名に ' がある時に区切りを失う）を直した
