# TASK-3220　自動回復・状態異常治療の対象選択
作者指定、#3220、#228、担当 Codex、起点 68ee67ce。単体の自動HP回復は技の射程内で有効な生存味方のうち残りHP割合が最小の者を選ぶ。治療もその技で解除できる異常がある者に絞り、同じ優先順とする。同率は近い順。一般兵とボスを区別しない。
自動選択の抽選を外すため対象と後続の乱数・戦況が変化し得る。明示対象、全体技、MP回復、攻撃、演出は維持。既存の回復・補助、再現性、新規の優先順・射程・治療試験を実行。Windows DLLは規定のコマンドで再作成し、独立レビューと本線検査を行う。2000体の実測は親 #3212 で継続。
```scope
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/native/core/battle_support.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_auto_triage.gd
deny: prototypes/09_strategy/data/**
```
