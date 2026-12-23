# #2673 段階7c 報告：効果「マウスに合わせて動く」

- 仕様書：docs/codex/tasks/ISSUE-2673-stage7c-mouse-follow.md（決めごと6点とも A に作者決定 2026-12-23。独立点検の指摘8点と小さい点を反映）
- 変更（scripts/strategy/）：`cutscene_filter_fields.gd`・`cutscene_filter_options.gd`・`cutscene_script_effects.gd`（欄と選択肢。CHOICES は2か所）、`cutscene_object_catalog.json`・`cutscene_band_menu.json`・`cutscene_blank_menu.json`（一覧の「アニメーション効果」の一番下）、`cutscene_object_motion_effects.gd`（動きの計算）、`cutscene_script_input.gd`（遅れの覚え）、`cutscene_canvas.gd`（覚えの持ち方・捨て方）、`cutscene_preview_mouse.gd`・`scenario_event_view.gd`（切替・場面切替で覚えを消す）
- 新規：試験 `tests/cutscene_script_s7_follow_values.gd`・`tests/cutscene_script_s7_follow_play.gd`
- 既存の試験の期待：`editor_issue_1645_effect_bands`（アニメーション効果の末尾に1件、99→100）、`editor_issue_1645_object_catalog`（自前の項目 OWN の末尾に1件）。実機の一覧との照合は変えていない

## できたこと
- 台本を書かずに、絵・文字の物や効果帯に付けるだけでマウスに合わせて動く
- 欄：動き方（マウスの場所へ寄る／元の場所からずれる）、追う割合（-200〜200%）、遅れ（秒、最初は 0.2）、横・縦の上限、横・縦の入切、追う時（いつも／左を押す間／右を押す間。離すと元へ戻る）
- 書き出しや、まだマウスを動かしていない時は元の場所のまま
- 保存形式は効果と欄が増えるだけ

## 制限
- 粒子とグループ制御には一覧に出るが効かない（振動と同じ扱い）
- 後ろに「座標の拡大縮小／回転(個別オブジェクト)」があると、ずらしも拡大・回転される
- 演出エディターの下見では「マウスを試す」が入の時だけ動く

## 試験（Godot 4.7.2、Linux xvfb、opengl3。leaked・SCRIPT ERROR なし）
- s7_follow_values（新規）99/0、s7_follow_play（新規）15/0（値と画素）
- 回帰33本：s7 の3本、s6 の全部、s5 の6本、s4_names 212、object_motion_effects 237、control_api 160、filter_objects 2173、object_catalog 37、effect_bands 4272、attached_effects 224、effect_selection 91、camera_panel 51、blank_menu 89、window_roundtrip 876、揺れの試験2本、motion_blur 26：失敗 0
- editor_cutscene_camera_shake は1件失敗（変更前は2件、別の保存先を使う試験の環境の都合）
- 独立レビュー：要修正1件（残像・モーションブラーの過去の時刻の呼び出しが遅れの覚えを書き換え、止まらず描き直し続ける）を直し、直す前は落ちる試験を2件足した
