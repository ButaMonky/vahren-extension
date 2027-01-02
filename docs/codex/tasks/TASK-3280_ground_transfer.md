# TASK-3280　地形・足場の高さ転送

#3280 #228。描画高速化Codex。起点 d5330575、codex/ground-transfer。作者の地形描画高速化、仕様書の登録、必要なC++・Windows DLLの更新、独立レビュー後の取り込み許可による。

地形の変更と物の破壊で得た矩形内だけ、地面と足場の四隅の高さをC++で一括処理する。足場追加が正のマスでは高さとの和を使い、ほかは地形の実際の四隅を使う。従来と同じ高さ・描画・順序を維持し、地図外を読まない。旧DLLでは従来処理に戻す。地図端、足場の有無、部分更新、地形変更、カメラ再入の照合と速度測定、独立レビュー、範囲とCIの検査を実施。Linuxバイナリ、地図、素材、AIや戦闘規則は変更しない。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/native/godot/terrain_native.h
allow: prototypes/09_strategy/native/godot/sprite_batch.cpp
allow: prototypes/09_strategy/native/godot/sprite_batch.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_ground_transfer.gd
allow: prototypes/09_strategy/tests/check_ground_transfer.gd.uid
deny: prototypes/09_strategy/data/**
```
