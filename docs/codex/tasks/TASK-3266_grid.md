# TASK-3266　地形変更時の門・射線・橋下の候補分類

#228 #3212 #3266。担当Codex。起点eaf7fd7a、codex/grid-candidate-reuse。作者の地形高速化、正式仕様登録、C++ と Windows DLL、独立レビュー後の取り込み許可に基づく。

object_grid_candidates の呼び出し中、同一の定義辞書で門・射線・橋下の候補判定を共有する。配置順と重複、states、broken、空配列を保つ。更新をまたいだ再利用はしない。最終判定、戦闘仕様、素材と描画品質を維持する。従来判定と候補の実体・順を比較し、変更と並べ替え、決定性、ビルド、範囲、独立レビュー、必須検査を確認する。

```scope
allow: prototypes/09_strategy/native/godot/battle_native_terrain.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_grid_candidates3266.gd
deny: prototypes/09_strategy/data/**
```
