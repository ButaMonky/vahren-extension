# TASK-3222　移動判断中の射程の再利用
作者依頼 #3212 の戦闘計算・C++高速化から #3222 を分離。#228、Codex、起点599b4a50。射程を確認してから、立ち止まるか決めるまでの同じ状態でだけ判定結果を再利用する。敵の射程だけで判定できない回復、原作式以外の技、追加技の順序を維持。実際の発動時は従来通り再確認する。
変更対象は下記 C++ の移動時の技判定、内部宣言と規定の手順で作成するWindows DLL。既存の攻撃・回復・決定性、ローカル別版で2000体実戦の画像比較、独立レビュー。#3201 の瓦礫処理やステージを変更しない。
```scope
allow: prototypes/09_strategy/native/core/battle_unit.cpp
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
