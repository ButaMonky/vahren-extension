# TASK-3270　地形変更時の区域探索

#3270 #3212 #228。担当は描画高速化Codex。起点c6d9bf2f、codex/terrain-local-regions。作者から地形高速化の正式仕様、C++・Windows DLL変更、独立レビュー後の本線取り込みを許可済み。

小範囲の地形更新で通行のつながりが変わる場合、局所探索で安全に証明できる範囲を更新する。地図の走査順に区域番号をそろえ、全域版と一致させる。片道や迂回路など同じ結果を保証できない場合は全域版を使用。地形、物量、判定、保存仕様に変更を加えない。専用試験で全域再構築と照合。移動層、門、橋下、途中復元、決定性、組み立てと変更範囲を確認する。

```scope
allow: prototypes/09_strategy/native/core/battle_terrain.cpp
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core_tests/local_regions3270_test.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
