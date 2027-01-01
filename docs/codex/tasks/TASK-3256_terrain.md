# TASK-3256　カメラ移動時の地形の描画命令削減

作者の大規模戦と広視野移動の高速化依頼。#228 #3256。担当Codex、起点0b76a1d4、codex/terrain3256。地形の仕様登録とC++、Windows DLL更新は作者許可済み。地面の色を描く四角を、間にある全ての描画群から1画素を超えて離れる場合に限り手前の同素材にまとめる。深度面の順序、頂点、対角線、色、UVとステージを保持する。前後関係、命令数、実機画素、決定性を検査し独立レビューとCIを受ける。ローカル専用の描画窓転写は対象外。

```scope
allow: prototypes/09_strategy/native/core/terrain_mesh.cpp
allow: prototypes/09_strategy/native/core_tests/terrain_batch3256.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
