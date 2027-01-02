# TASK-3290　状態治療の候補がいない場合の反復探索を省く

#3290 #228 #3212。描画高速化Codex。起点f8d9a3b0、codex/cure-presence。作者の2000体戦の停止改善、仕様書、C++・Windows DLL変更、独立レビュー後の取り込み許可による。

一人ずつ行動する間だけ陣営ごとに治療の必要があり得る状態を記録。単体は負値、範囲はゼロ以下で区別する。行動中の攻撃や治療による状態変化を追加し、治療後もその刻みでは候補を消さない。候補があれば従来の探索と対象順を保つ。台本のコールバックがある場合や管理範囲外の陣営は従来処理。技選択の結果、乱数、戦闘の決定性、地形、ステージを変えない。専用検査、既存試験、実測と適用限界を報告する。

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_core.cpp
allow: prototypes/09_strategy/native/core/battle_damage.cpp
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
