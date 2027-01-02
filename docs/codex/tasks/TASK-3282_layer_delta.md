# TASK-3282　通行条件の差分更新

#3282 #228。描画高速化Codex。起点 f2fd6d53、codex/terrain-layer-delta。作者の地形高速化、仕様登録とC++・Windows DLL変更、独立レビュー後の取り込み許可に基づく。

大量破壊・地形変化で追加移動層ごとの通行可否か費用が変わったマスの周囲だけ接続を再計算する。高さ、穴、移動規則、境界、区域判定の範囲と順序は維持。無効な接続表は全域で再構築。重複マス、費用のみの変更、通行、区域、途中保存、決定性、橋下と洪水を検証し、旧版と処理時間を比較。地図、素材、描画品質には変更なし。

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_terrain.cpp
allow: prototypes/09_strategy/tests/check_layer_delta.gd
allow: prototypes/09_strategy/tests/check_layer_delta.gd.uid
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
