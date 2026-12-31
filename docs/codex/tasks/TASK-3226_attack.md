# TASK-3226　攻撃AIの判定の共有

作者指定、担当Codex。#228 #3212 #3226、起点 c1eb3b59。承認済みの戦闘計算の仕様書、C++ と Windows DLL。ゲージ不足時は不要な発動選択を省く。行動判断が同じ間に限り同一対象への距離を共有し、同じ相手を探し直さずに済むようにする。技登録時の分類で候補の検討を軽くする。操作、移動、先制、射程、召喚、回復、使用順、乱数、戦闘結果は維持。再探索のタイミングは次の判断へ持ち越さない。ローカル固有の近接対象選択やMP待ちは本線へ移さず、両版で別々に試験。独立レビュー、既存の複数技・回復・召喚・決定性試験、ローカル実機2000体戦の記録と画像比較、規定ビルド・本線検査で確認する。

```scope
allow: prototypes/09_strategy/native/core/battle_unit.cpp
allow: prototypes/09_strategy/native/core/battle_damage.cpp
allow: prototypes/09_strategy/native/core/battle_attack_ai.cpp
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_attack_scan.gd
deny: prototypes/09_strategy/data/**
```
