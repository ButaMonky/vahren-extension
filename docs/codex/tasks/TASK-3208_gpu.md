# TASK-3208　移植技の通常画像をまとめてGPUへ送る
作者依頼 #3208、#228、担当 Codex、起点 2209bc29。煙・花・光弾・光線等の通常画像で同一テクスチャの矩形を連続させ、GPUの一括描画を利用する。重なる部分の描画順、画像、色、変換、戦闘判定を保持する。実際の2000体乱戦で描画呼出・画質・負荷を検証し60fpsを目指す。独立レビューを行う。
以下の native/ 描画処理とWindows DLL変更を許可。Linux同梱版・旧DLLでも従来の描画を維持。照合値変更不可。
```scope
allow: prototypes/09_strategy/native/godot/terrain_native.h
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/native/godot/shot_batch.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_visual.gd
allow: prototypes/09_strategy/tests/check_shot_batch.gd
deny: prototypes/09_strategy/data/**
```
