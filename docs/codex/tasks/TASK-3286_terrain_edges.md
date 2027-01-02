# TASK-3286　破壊・地形変化での移動層の経路更新

#3286 #228。描画高速化Codex。起点4e409df0、codex/terrain-edge-conditions。作者の地形・大量破壊高速化、正式仕様登録、C++・Windows DLL変更、独立レビュー後の取り込み許可による。

通行情報の更新中は各移動層の上り・下り制限を固定し、隣接判定に使う。地図外の始点は方向ごとに除外済みであることを利用する。境界表・穴・斜め・片方向・飛行・門・橋・移動費用・区域番号・戦闘結果を維持する。地図や技の仕様を変更しない。旧版との出力比較、既存の経路・決定性試験、処理時間、独立レビューを記録する。

```scope
allow: prototypes/09_strategy/native/core/battle_terrain.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
