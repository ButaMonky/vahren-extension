# TASK-3202　乱戦と地形窓の同時更新
作者の依頼、#3198、#3202、#228。基点70d9f1de。担当 Codex。
同じフレームで静物の登録が必要になり描画窓も移動したら新しい窓で登録する。静止時の状態反映、遮蔽、地形変更、通常のパンを維持する。実機で登録回数と画面復帰を確認する。ステージと素材、C++ は対象外。
```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_window_statics.gd
deny: prototypes/09_strategy/data/**
```
