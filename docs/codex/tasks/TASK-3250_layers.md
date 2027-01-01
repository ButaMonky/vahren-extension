# TASK-3250　多数マス変更時の移動層の並列更新

#228 #3212 #3250。担当Codex、起点114ab86b、codex/layers3250。作者の地形高速化・正式仕様登録・C++・Windows DLL・独立レビュー後の取り込み許可に基づく。32マス以上で追加移動層3以上、層数一致、橋下なしのときだけ最大4作業で独立した層の辺と区域を更新する。全完了後に共通の経路を失効する。少数や未対応、橋下ありの場合は順次更新。戦闘結果・画質を維持。移動層の結果と時間、決定性、橋、独立レビュー、CIを検証。

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_terrain.cpp
allow: prototypes/09_strategy/native/godot/battle_native.h
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/native/godot/battle_native_terrain.cpp
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_layer_group.gd
deny: prototypes/09_strategy/data/**
```
