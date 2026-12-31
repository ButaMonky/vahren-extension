# TASK-3248　大量破壊時の通行再計算

#228 #3212 #3248。担当Codex、起点65c925e2、codex/move3248。作者の地形高速化・正式仕様登録・C++・Windows DLL・独立レビュー後の取り込み許可に基づく。変更分内で地形、空白、足場、遮蔽、物の移動費用が一致するマスの移動値を再利用。境界ありの斜め移動判定で同一終点の縦横判定を共有。戦闘結果・画質・ステージを維持。少数・多数・橋・決定性と旧版一致を試験する。

```scope
allow: prototypes/09_strategy/native/core/battle_terrain.cpp
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_move_updates.gd
deny: prototypes/09_strategy/data/**
```
