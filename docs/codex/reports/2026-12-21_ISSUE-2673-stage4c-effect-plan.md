# #2673 段階4c 報告：effect の計画と重さの数え方

- 仕様書：docs/codex/tasks/ISSUE-2673-stage4-effect.md（4c。9章は作者に相談中で、おすすめ A で作成）
- 変更：`cutscene_script_render.gd`（`_plan_effect` 新設・`_open_pass` に重さ・`_reachable`/`buffer_spec` が effect を渡す。plan_of にはまだつながない）、`cutscene_object_filter_chain.gd`（効果ごとの段の数を数える `stage_count`）、`cutscene_script_effects.gd`（途中の effect で重さの上限を超える物は Lua で先に断る）
- 新規：試験 `tests/cutscene_script_s4_plan.gd`

## できたこと
- 途中の effect を描く回の重さを「幅×高さ×(1＋効果の段の数)」で数える（段階2の上限 16,777,216 画素の中）
- 効果の段の数は、画面の外で効果の部品を1度組んで数え、種類ごとに覚える
- 1回分で上限を超える途中の effect は掛けずにログ（obj.w が広がったまま残らない）
- 時間で動く効果（ラスター・波紋・ワイプ・ノイズ・揺らぎ）の漏れを総当たりで確かめた

## 注意（この段階だけの状態）
- GPU の描き手はまだ変えていない。途中の effect の見た目は段階3と同じ（4d で切り替え）
- effect を呼ばない文の描画リストが段階3と1文字も変わらないことを基準値で確かめた

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s4_plan（新規）：成功 28 失敗 0
- s4_names 212/0、s4_route 44/0、s4_route_draw 14/0、control_api 160/0、control_draw 30/0、cutscene_object_motion_effects 237/0、s2_draw 68/0、s2_buffers 90/0、s3_pixels 80/0、s3_draw 34/0、s3_readback 70/0
- 独立レビュー：承認
