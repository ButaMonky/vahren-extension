# #2673 段階4b 報告：obj.effect の道の分け方

- 仕様書：docs/codex/tasks/ISSUE-2673-stage4-effect.md（4b、3章・4.4。9章は作者に相談中で、おすすめ A で作成）
- 変更：`cutscene_script_control.gd`（Lua の `obj.effect` を作り直し、描画リストへの記録）、`cutscene_script_effects.gd`（`lua_effect`・`pose_change`・`timed`）、`cutscene_script_render.gd`（effect 命令はまだ素通し）
- 新規：試験 `tests/cutscene_script_s4_route.gd`（画面なし）、`tests/cutscene_script_s4_route_draw.gd`（画素）

## できたこと
- 何も描く前に呼んだ絵・写しの効果：今までどおり物の効果の並びに入る。絵が大きくなる効果では obj.w・obj.h も変わる
- 描く途中で呼んだ絵の効果：描画リストに effect 命令を記録し、obj.w・obj.h を新しい大きさにする
- 動きの効果（座標・拡大率・回転・透明度など）：obj の値にその場で足す・掛ける（例：拡大率 X 200 は横2倍・縦1倍）
- この作品に無い効果・途中の写しの効果：何もせず名前ごとにログ1回
- 1回の文で16回まで、大きさ 4096 を超える効果は掛けない

## 注意（この段階だけの状態）
- 途中の effect を描き手が実際に掛けるのは 4d。それまでは「旧動作の保持」として、途中の絵の効果も物の効果の並びにも入れるので、見た目は段階3までと同じ（draw → effect → draw なら両方の写しに効果が掛かる）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s4_route（新規）：成功 44 失敗 0（Lua が効果の結果の表を読めることを含む）
- cutscene_script_s4_route_draw（新規）：成功 14 失敗 0（Canvas と PreviewCanvas、前置きの後の draw と draw→effect→draw の見た目が段階3と同じ）
- s4_names 212/0、control_api 160/0、control_draw 30/0、cutscene_object_motion_effects 237/0、cutscene_unified_band_effects 50/0、s2_draw 68/0、s2_multi 66/0、s3_pixels 80/0、s3_draw 34/0
- 独立レビュー：承認（4d までに、effect を呼ばない文の描画リストを段階3の基準値と比べる試験を足すとよい、との気づき）
