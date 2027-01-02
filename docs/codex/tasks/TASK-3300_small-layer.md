# TASK-3300　少数マスの破壊・高さ変更時の移動層更新

#3300 #228。描画高速化Codex。起点3b89d0b2、codex/small-layer-refresh。作者の地形更新高速化、C++・DLL、独立レビュー後の取り込み許可による。

追加移動層が12以上で独立な場合、1～31セルでも全層をまとめて渡す。通行差のある層が3未満なら順次処理。高さ・穴の共有変更時も12層以上なら既存の並列経路を使う。橋下、未初期化、旧DLLでは従来の順次処理を維持。32未満の圧縮転送は行わない。区域と保存内容、戦闘決定性、ローカルの移植兵2000体で検証。

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_terrain.cpp
allow: prototypes/09_strategy/native/godot/battle_native_terrain.cpp
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/tests/check_layer_group.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
