# TASK-3218　待ち時間中の通常技の探索を省く
作者依頼 #3212 の既承認範囲から #3218 を分離。#228、担当 Codex、起点 49ab3a87。
通常の自動攻撃で技が発動できない時点の走査を省く。能力強化の候補を調べた時の能力値を再利用する。先制、突撃、明示命令、MP待ち、兵0の拒否理由、射程外を含む上位抽選、全体技の順序、同点と乱数を維持。回復対象の仕様変更や #3201 の瓦礫処理は含めない。
Windows DLLを規定のコマンドで再作成。独立レビュー、発動・強化試験、決定性、別ローカル2000体での判断・画像比較を行う。親の平均30fps・目標60fpsは未達なら継続。
```scope
allow: prototypes/09_strategy/native/core/battle_unit.cpp
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
