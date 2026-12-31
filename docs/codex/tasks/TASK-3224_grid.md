# TASK-3224　地形更新時の対象の分類
#3212 の戦闘計算・地形高速化で作者が許可した仕様書、C++、Windows DLLの範囲。#3224、#228、担当Codex、起点74bb3598。地形変更の門・射線・橋下の候補をC++で配置順に一度抽出。更新をまたぐ保持は行わず、候補が空でも既存の消去処理を行う。従来の射線・橋下・門の判定、#3201 の瓦礫やAI、兵の結果は変えない。旧DLLは全件走査。独立レビュー、候補と全件の比較、橋・射線・決定性、別ローカルの実戦画像と処理時間、規定のビルドと本線検査を確認する。
```scope
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/native/godot/battle_native.h
allow: prototypes/09_strategy/native/godot/battle_native_terrain.cpp
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/object_shots.gd
allow: prototypes/09_strategy/scripts/object_under.gd
allow: prototypes/09_strategy/tests/check_grid_candidates.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
