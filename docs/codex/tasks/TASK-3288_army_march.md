# TASK-3288　軍の隊列の経路探索を並列化

#3288 #228 #3212。描画高速化Codex。起点1f165046、codex/army-march-paths。作者の2000体戦の停止改善、仕様書、C++・Windows DLL変更、独立レビュー後の取り込み許可による。

軍が作戦を見直すとき、各兵の枠への経路を陣営ごとにまとめる。地図は読み取り専用、探索表とヒープは作業者ごとに分け、経路は元の命令順で確定する。小規模な命令では直列のまま。命令の撤回より前に反映する。作戦、乱数、飛行、移動費用、空白、門、橋下・橋上、同距離の優先順、戦闘結果を変えない。地図・技や経路の再探索条件は対象外。既存の決定性と移動の試験、経路の一致、性能と限界、独立レビューを記録する。

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_army_tactics.cpp
allow: prototypes/09_strategy/native/core/battle_move_style.cpp
allow: prototypes/09_strategy/native/core/battle_pathfind.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
