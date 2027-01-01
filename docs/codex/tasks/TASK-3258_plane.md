# TASK-3258　水平な地形のGPU転送

作者の大規模乱戦とカメラ移動時の停止改善依頼。#228 #3258、担当Codex、起点71a55233、codex/plane3258。地形の仕様登録とC++・Windows DLLの作者許可に基づく。
通常の矩形出力はTASK-3256のままとし、GPU転送用の指定を追加。格子の共有辺だけで接する同標高の水平な地面に限り同じ素材をまとめる。水際の多層合成、側面、異なる高さを追い越す場合は従来の矩形検査を維持。深度、UV、頂点、地形量、ステージと戦闘結果を保つ。通常版との画素ごとの重なり、実機の再入・地形更新、決定性を確認し、独立レビューとCIを受ける。

```scope
allow: prototypes/09_strategy/native/core/terrain_mesh.cpp
allow: prototypes/09_strategy/native/core/terrain_mesh.h
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/native/core_tests/terrain_plane3258.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
