# TASK-3234　攻城判断の到達判定を同じ区域で共有する

#228 #3212 #3234、担当Codex、起点96f66899。作者の攻撃AI再探索削減と2000体戦の高速化依頼。攻城判断1回の中で陣営、移動種、自分の区域が同じ場合だけ敵への到達判定を再利用する。攻撃先の採点、発令順、乱数、再判定周期、戦闘結果を維持。城門と城壁の既存試験、判断間の更新、区域と移動種の分離、ローカル2000体戦で検証。#480 #481 の仕様追加、DLL、地図の変更なし。

```scope
allow: prototypes/09_strategy/scripts/siege_ai.gd
allow: prototypes/09_strategy/tests/check_siege_scan.gd
deny: prototypes/09_strategy/data/**
```
