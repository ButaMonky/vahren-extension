# TASK-3274　広視野の地形描画命令

#3274 #228 #3212。担当は描画高速化Codex。起点4c6cbac4、codex/terrain-spatial-batches。作者の地形高速化と仕様登録、C++・DLLの変更及び独立レビュー後の本線取り込み許可に基づく。

地形の描画先を区画に分け、同じ素材の描画をまとめても間の描画との重なりに影響しない場合に限り命令を統合する。地形や素材、頂点、UV、陰影、深度を変えない。対象面積は単体計測と実機試験で決める。順序検査、画素比較、決定性、独立レビューと範囲検査を行う。

```scope
allow: prototypes/09_strategy/native/core/terrain_mesh.cpp
allow: prototypes/09_strategy/native/core_tests/terrain_spatial3274.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
