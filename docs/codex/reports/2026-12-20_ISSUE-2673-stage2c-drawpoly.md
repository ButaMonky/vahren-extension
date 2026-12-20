# #2673 段階2c 報告：obj.drawpoly を描く

- 仕様書：docs/codex/tasks/ISSUE-2673-stage2-script-draw.md（5章 2c、判断1A：drawpoly の奥行きは遠近あり）
- 変更：`cutscene_script_render.gd`（drawpoly を三角形に分ける・遠近・裏面・描き手 Drawer）、`cutscene_object_filter_chain.gd`（2行）、`cutscene_script_control.gd`（poly の命令に w・h・UV 省略の印、物の Z）
- 新規：`shaders/cutscene_script_draw.gdshader`（サンプラー clip・clamp・loop・mirror・dot）、試験 `tests/cutscene_script_s2_poly.gd`

## できたこと
- drawpoly の全部の形（引数で1枚・四角形の表・頂点の表、色つき）
- 遠近：奥行きが違う四角形は 8×8、三角形は 4 段に分けて、絵が斜めにゆがまないように描く
- 裏面（culling）、カメラの後ろの面は描かない、サンプラー5種
- 分けた後の三角形は 1 回の文で 131072 個まで（独立レビューの指摘で、1つの命令の中でも打ち切るよう直した）

## 仕様からの違い
- 子画面は作らず、段の描画面の中の部品（Drawer）で描く。段と一緒に捨てられる
- draw と drawpoly を混ぜたとき、draw（奥から順）が先、drawpoly（呼んだ順）が後
- 引数で渡した UV は範囲に収めず、範囲外はサンプラーに任せる

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s2_poly（新規）：成功 85 失敗 0（奥行きの違う四角形 16384 個で上限内に収まる試験を含む）
- s2_draw 68/0、control_api 160/0、control_draw 30/0、motion_effects 237/0、unified_band_effects 50/0
- 独立レビュー：上限の指摘1点を直した
