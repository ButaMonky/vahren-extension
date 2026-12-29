# TASK-3188　大地図のカメラ移動時の地形描画
作者が仕様書登録と必要時のC++・Windows DLLを許可。03cd5e47 起点。地形窓を切り替える際の同期再計算と転送を減らす。地面・深度・飾りの順と地形変更の反映を保ち、地図・戦闘計算・天候は変更しない。#2622 の作業は独立して保全する。

## 検証
2000体の実描画で往復・連続移動の最長フレームと60fpsの達否、復帰時の画像、地形更新、同じ種の決定性を確認。旧拡張との互換を保つ。取り込み前に独立レビューを受ける。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/slope_renderer.gd
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/native/godot/terrain_native.h
allow: prototypes/09_strategy/native/core/terrain_mesh.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/bench_terrain_pan.gd
allow: prototypes/09_strategy/tests/bench_terrain_pan.gd.uid
deny: prototypes/09_strategy/native/third_party/**
deny: prototypes/09_strategy/bin/*.so
```
