# TASK-3204　乱戦時の演出の重複判定
#228、#3204。作者のC++高速化依頼。#3199 の ee82b4bc を起点とし、担当は Codex。native/godot/ 配下の専用 C++ と TerrainNative の追加、Windows 配布 DLL の再構築・変更を許可する。描画候補の絞り込みだけを行い、順序、色、攻撃と乱数、照合値を維持する。既存のDLLでも起動できるようにし、判定結果を比較する。地図・技データとLinux用バイナリは変更しない。
```scope
allow: prototypes/09_strategy/scripts/dense_battle_fx.gd
allow: prototypes/09_strategy/native/godot/dense_fx.cpp
allow: prototypes/09_strategy/native/godot/terrain_native.h
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_native_dense_fx.gd
deny: prototypes/09_strategy/data/**
```
