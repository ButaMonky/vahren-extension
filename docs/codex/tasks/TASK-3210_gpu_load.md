# TASK-3210　巨大な技画像の塗り面積削減と頂点処理
追加登録。初見時のGPUからの同期読み戻しを防ぐため、読み込み時に透明区画の情報を保持する。旧登録ac18dbbbを含む合計範囲。
作者依頼 #3210、#228、担当 Codex、起点5462d4c8。拡大した半透明の技画像の透明範囲の塗りを除き、位置・回転・拡縮をGPUで反映する。画質・順序と旧DLL互換を保ち、移植兵2000体の実戦で60fpsを目標に検証。独立レビューを行う。
次の native/ 描画実装とWindows DLLの変更を許可。照合値変更不可。
```scope
allow: prototypes/09_strategy/native/godot/terrain_native.h
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/native/godot/shot_batch.h
allow: prototypes/09_strategy/native/godot/shot_gpu.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_visual.gd
allow: prototypes/09_strategy/scripts/shot_gpu.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/tests/check_shot_gpu.gd
deny: prototypes/09_strategy/data/**
```
