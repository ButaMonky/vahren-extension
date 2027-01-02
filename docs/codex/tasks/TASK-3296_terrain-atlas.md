# TASK-3296　地形変更時の未使用の上面画像の合成を省く

#3296 #228。描画高速化Codex。起点43332dab、codex/terrain-atlas-demand。作者の地形描画高速化・仕様書・C++とWindows DLL変更・独立レビュー後の取り込み許可による。

上面を別に作る描画では要求されない旧模様を区画ごとに初回参照時に生成。以後は更新対象の区画内を従来通り更新する。岸・深度・境界・汚れた区画の通知・通行と戦闘結果を維持する。未参照・既参照・端・再設定の照合、実機の時間と画像、決定性および限界を報告する。

```scope
allow: prototypes/09_strategy/native/core/terrain_mesh.cpp
allow: prototypes/09_strategy/native/core/terrain_mesh.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_terrain_atlas_lazy.gd
deny: prototypes/09_strategy/data/**
```
