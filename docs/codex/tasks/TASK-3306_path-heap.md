# TASK-3306　経路を一斉に計算する時の候補の取り出し

#3306 #228。起点698591bd、codex/path-four-heap。描画高速化Codex。作者の乱戦・経路高速化、C++とWindows DLL、独立レビュー後の取り込み許可による。

A*の候補管理だけを4分ヒープに変更し、優先度・マス番号を含むキーの順序を維持する。古い候補の除外、二層通行、判定規則、探索範囲を変えない。指定4地図、同点の迂回、巨大地図、橋上下、決定性、ローカルの移植兵2000体乱戦で比較。

```scope
allow: prototypes/09_strategy/native/core/battle_pathfind.cpp
allow: prototypes/09_strategy/tests/check_route3254.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
