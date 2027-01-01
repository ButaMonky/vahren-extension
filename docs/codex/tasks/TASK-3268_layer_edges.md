# TASK-3268　地形更新時の追加移動層の再計算

#228 #3212 #3268。担当は描画高速化Codex。起点6472fd2b、codex/terrain-layer-edges。作者の地形高速化、正式仕様登録、C++ と Windows DLL、独立レビュー後の取り込み許可に基づく。

地上の歩行可否と移動費用だけが変わったとき、追加移動層では高さと穴の有無が同一で接続表と区域表が有効なら接続の再計算を省く。高さ・穴・移動規則の変更、未構築の表、各層固有の更新、橋下と部隊への通知は従来の手順を維持する。地形・景観・戦闘仕様・保存形式は変更しない。各層の接続・費用・区域を従来版と照合し、決定性、組み立て、独立レビュー、範囲検査、必須検査を確認する。

```scope
allow: prototypes/09_strategy/native/core/battle_terrain.cpp
allow: prototypes/09_strategy/native/core_tests/layer_edges3268_test.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
