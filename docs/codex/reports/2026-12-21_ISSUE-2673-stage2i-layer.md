# #2673 段階2i 報告：ほかの段と直前の段を読む（load "layer"・"before"）

- 仕様書：docs/codex/tasks/ISSUE-2673-stage2-script-draw.md（5章 2i、触るファイルを追記）
- 変更：`cutscene_canvas.gd`（読まれた段の子画面）、`cutscene_script_render.gd`（段の絵の参照、`layer_key`）、`cutscene_script_control.gd`（load の "layer"・"before"、段の表）、`cutscene_script_assets.gd`（段の絵を1コマ8種類まで数える）、`cutscene_object_motion_effects.gd`・`cutscene_sample.gd`（作品を渡して段の表を作る）
- 新規：試験 `tests/cutscene_script_s2_layer.gd`

## できたこと
- `obj.load("layer", 段[, 効果を含めるか])`：その段の物の絵（効果の前／後）を物の画像にする。物の無い段・自分の段・範囲外は false
- `obj.load("before")`：1つ下の段の物を効果込みで読む
- 読まれた「段×効果の前後」ごとに、その物だけを描いた子画面を作る。1コマ8種類まで（超えたら false、ログ1回）。読む物の数は下の絵と合わせて1コマ4つまで
- 段の表は画面ごとではなく、その時の作品から作る（画面が複数あっても影響し合わない）

## AviUtl2 と違う所・まだ
- 互いに読み合う物は、相手側の絵が空になる（止まらないための近似。仕様の「前のコマ」とは少し違う）
- 同じ段に物が複数あるときは最初の1つだけを写す
- 画像合成の中・テキストの `<?…?>` の中では load("layer") は false
- 気づき（今回は直さない）：`obj.layer` が実際の段より1大きく見える箇所がある（既存。別に確かめる）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s2_layer（新規）：成功 78 失敗 0（合格項目1〜5、上限8、別の画面が present しても動く）
- tests/cutscene*.gd 48本：既知の2本（cutscene_layer_order_pixels、cutscene_person_cast_fixture）以外は成功。leaked・SCRIPT ERROR なし
- 独立レビュー：指摘（子画面の上限、段の表を共有の変数に持たない、試験の弱い所）を直して承認
