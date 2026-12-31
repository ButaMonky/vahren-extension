# TASK-3246　地形転送と斜め移動時の描画窓更新

#228 #3212 #3246。担当Codex、起点0607003c、codex/pan3246。作者依頼の広視野・2000体戦のカメラ停止改善、地形高速化の正式仕様登録、C++・Windows DLLおよび独立レビュー後の取り込み許可に基づく。四角形の頂点を共有して同じ対角線・描画順・色・座標を維持する。斜め移動時の窓更新は現行の先読み・再利用・画像の一致を検証して有効な場合のみ採用する。戦闘仕様・ステージ・画質を維持。等倍と拡大、往復、破壊、決定性、旧版との比較、独立レビュー、CIを行う。ローカルの地形転写と遮蔽キャッシュは別経路で検証する。

```scope
allow: prototypes/09_strategy/native/core/terrain_mesh.cpp
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_pan_surface.gd
deny: prototypes/09_strategy/data/**
```
