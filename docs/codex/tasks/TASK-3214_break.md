# TASK-3214　破壊アニメ中の地形再計算を分離
作者依頼 #3214、#3212、#228。Codex担当。起点 267c3644。
物の破壊自体の通知は維持する。連番だけの切り替えで地表の高さ・種類が変わらない場合は、背景の再構築を避け、古い輪郭と新しい輪郭を含む物の奥行きを更新する。カメラ移動、同時の地形変更、通行・足場、火と音・子のイベントを維持。ステージ、素材、戦闘ルール、DLLは対象外。独立レビューと検査を行う。
```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_break_depth3214.gd
deny: prototypes/09_strategy/data/**
```
