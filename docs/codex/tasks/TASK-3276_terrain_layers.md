# TASK-3276　地形変化時の移動情報更新

#3276 #228。描画高速化Codex。起点41e2b4ac、codex/terrain-layer-samples。作者の地形高速化、仕様登録とC++・Windows DLL変更、独立レビュー後の取り込み許可に基づく。

大量破壊・地形変更で独立した追加移動層の高さ反映を並列化し、分類ごとの移動値をC++で展開する。辺の再計算は情報が有効で通行と費用が不変なら省く。区画の重量、穴、境界、門、橋下、移動費用、速度と区域の結果を守る。独立性の条件を満たさない層や旧DLLに従来経路を残す。区域・途中保存・決定性・橋下・地形更新時間を比較し、範囲検査と独立レビューを行う。

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_terrain.cpp
allow: prototypes/09_strategy/native/godot/battle_native.h
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/native/godot/battle_native_terrain.cpp
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/tests/check_layer_samples.gd
allow: prototypes/09_strategy/tests/check_layer_samples.gd.uid
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
