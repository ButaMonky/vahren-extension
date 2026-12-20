# #2673 段階2b 報告：obj.draw を描く

- 仕様書：docs/codex/tasks/ISSUE-2673-stage2-script-draw.md（5章 2b）
- 新規：`scripts/strategy/cutscene_script_render.gd`（描き手：draw ごとの値のまとめ、rx・ry の行列、billboard、四角の計算、合成モードの名前直し）、試験 `tests/cutscene_script_s2_draw.gd`
- 変更：`cutscene_script_control.gd`（「スクリプト制御(描画)」の段を返す。旧「写し」の段を置き換え）、`cutscene_object_filter_chain.gd`、`cutscene_object_motion_effects.gd`（draw の後の効果を外す、引数なし `obj.effect()` で前へ移す）、`cutscene_canvas.gd`（帯の合成が通常のときだけスクリプトの合成モード）

## できたこと
- obj.draw の位置・拡大・不透明度・X/Y/Z 軸回転（遠近なし、判断1A）、呼んだ時の obj の値の差、billboard、合成モード
- frm に描いたときだけ段を作る（描かない文は今までどおり軽い）

## 仕様からの違い・残り
- 描き手は自前の子画面を持たず、今の写しの段の仕組み（物の子画面1枚に四角を貼る）に乗せた。2d（仮想バッファ）で子画面と release を足す
- sampler・culling・blend の "force" はまだ使わない
- obj.w・obj.h はメッセージ窓だけ。ほかは 2e で測る
- 物に Z 軸回転があるとき、draw の位置の差も一緒に回る（AviUtl と少し違う）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_s2_draw（新規、再生と下見の両方）：成功 68 失敗 0
- cutscene_script_control_api 160/0、cutscene_script_control_draw 30/0、cutscene_object_motion_effects 237/0、cutscene_unified_band_effects 50/0
- 独立レビュー：承認
