# TASK-3198　大編成の技・燃焼・AI
作者の依頼と §2 により新規登録。起点70d9f1de、#228・#3198。担当 Codex。
- 大規模編成での戦闘AIの命令超過を調査し、無限ループを止める制限、エラー時の要求破棄、通常編成の動作を保つ。
- 密集した演出の重複と負荷を減らす。戦闘の当たり判定と弾道は維持し、燃焼の描画も改善する。地図・技・台本・素材の変更なし。
- 乱数を控えた実素材2000体の夜戦で60fpsを目標に計測。独立レビュー、決定性・既存AI・原作技の回帰検査を実施。ローカルのみの編成火災は独立検査し本線へ混入させない。
```scope
allow: prototypes/09_strategy/scripts/battle_ai_script.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/fire_smoke.gd
allow: prototypes/09_strategy/scripts/dense_battle_fx.gd
allow: prototypes/09_strategy/tests/check_dense_battle_fx.gd
deny: prototypes/09_strategy/data/**
```
