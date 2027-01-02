# TASK-3272　広視野の斜め移動

#3272 #3212 #228。担当は描画高速化Codex。起点2d38cb05、codex/wide-window-motion。作者の地形高速化、仕様登録と独立レビュー後の本線取り込みの許可に基づく。

広い地形描画窓で連続移動中に範囲を切り替える場合、もう一方の軸で次の切り替え前に余白が尽きると予想されるときは、同時に進めて描画回数を減らす。本線で復帰時の合成画素差を再現したため #3139 の地図座標によるサンプル補正を先に行い、同じ補正下で更新方式を比較する。窓の大きさ、通常範囲の転写、戦闘規則、地図は変えない。画面の包含、往復、画素比較、戦闘の決定性を検査。範囲検査と独立レビューを行う。

```scope
allow: prototypes/09_strategy/shaders/terrain_window_sample.gdshader
allow: prototypes/09_strategy/shaders/terrain_window_sample.gdshader.uid
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_wide_window3272.gd
allow: prototypes/09_strategy/tests/check_wide_window3272.gd.uid
deny: prototypes/09_strategy/data/**
```
