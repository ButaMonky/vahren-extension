# #2673 段階4d 報告：描き手の中で途中の effect を掛ける

- 仕様書：docs/codex/tasks/ISSUE-2673-stage4-effect.md（4d。9章の12点は作者の決定ですべて A。決定の行を追記）
- 変更：`cutscene_script_render.gd`（効果の鎖を描き手の中で入れ子にする、二相の更新、解放）、`cutscene_object_filter_chain.gd`（描き手へ鎖の部品を渡す所だけ）、`cutscene_script_control.gd`（旧動作の保持の1行を外す）
- 新規：試験 `tests/cutscene_script_s4_draw.gd`
- 試験の期待の更新（4d の仕様どおり）：`s4_route`（途中の effect は物の効果の並びに入らない）、`s4_route_draw` 試験16（draw → effect → draw は後の写しだけに効果）、`s4_plan` 試験6（plan_of が効果の回を作る）

## できたこと
- 描く途中で呼んだ effect が、その時の絵にだけ掛かる（AviUtl2 と同じ考え方）。例：draw → effect("ぼかし") → draw で、後の写しだけがぼける
- 既にある効果の部品（約50種）をそのまま描き手の中で使うので、帯の効果と同じ見た目
- 静的な効果はコマが進んでも作り直さない。時間で動く効果（ラスター・波紋・ワイプ・ノイズ・揺らぎ）は動く
- 回が減る書き換えでも効果の絵が消えず、子画面と鎖の数が増え続けない。上限を超えた効果は素通しで、それまでの効果は描かれる

## 違い・まだ
- 時間で動く効果を含む文は、回の子画面も毎コマ描き直す（描く順番を守るため。重さの上限で数は抑える）
- 画素の関数との関係・AviUtl2 の書き方の通しの試験は 4e

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s4_draw（新規）：成功 103 失敗 0（再生と下見の両方）
- s4_route 44/0、s4_route_draw 14/0、s4_plan 28/0、s4_names 212/0、control_draw 30/0、cutscene_object_motion_effects 237/0、s2_buffers 90/0、s3_readback 70/0、cutscene_object_filters 160/0
- tests/cutscene*.gd 59本：既知の2本以外は成功（cutscene_audio_effects に終了時の leak の WARNING が1行。音声の後始末で、以前の一斉実行でも1度出ており今回の変更とは無関係と見ている）
- 独立レビュー：指摘（回が減る時の鎖の親、試験11の画素、言い回し）を直して承認
