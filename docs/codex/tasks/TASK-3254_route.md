# TASK-3254　戦闘中の長距離探索
作者の巨大地図の探索修正・高速化と本線統合依頼。#228 #3254、担当Codex、起点f03ab7c3、codex/route3254。C++、Windows DLLの更新を許可。逆向きA*で優先度が古い候補を展開せず、2万回で有効な経路を捨てない。通行条件と同点時の順序を維持し、到達不能の打切りは通行不可が確定する時のみ。実地図384/385/393/484と合成巨大地図、橋上下、決定性、独立レビューとCIで検査。ステージ、別系統のBattleMap探索と命令処理は変更しない。

```scope
allow: prototypes/09_strategy/native/core/battle_pathfind.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_route3254.gd
deny: prototypes/09_strategy/data/**
```
