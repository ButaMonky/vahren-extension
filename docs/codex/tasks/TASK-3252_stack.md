# TASK-3252　大量破壊時の物の積み上げ再集計

#228 #3212 #3252。担当Codex、起点337fe539、codex/stack3252。作者の地形高速化・正式仕様登録・C++・Windows DLL・独立レビュー後の取り込み許可に基づく。自動配置を凍結した戦闘で256件以上を対象とし、置いた順に占有・足場・移動費用と土台高を再集計する。複雑な形状・状態の判定は既存関数を利用。子の更新と接続の計算は維持する。未対応時は旧経路。配置と全マスの同値比較、決定性、橋、時間、独立レビュー、CIを確認。画質や戦闘仕様を変えない。

```scope
allow: prototypes/09_strategy/scripts/battle_map.gd
allow: prototypes/09_strategy/native/godot/auto_placement_native.cpp
allow: prototypes/09_strategy/native/godot/auto_placement_native.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_stack3252.gd
deny: prototypes/09_strategy/data/**
```
