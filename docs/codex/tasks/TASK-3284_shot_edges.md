# TASK-3284　技画像の透明な縁の処理

#3284 #228。描画高速化Codex。起点584ad64b、codex/shot-edge-extension。作者の乱戦中の技高速化、正式仕様登録、C++・Windows DLL変更、独立レビュー後の取り込み許可による。

広視野での乱戦で技の初回出現時に発生する画像処理の停止を短縮する。現行の画像選別・アルファ・同距離の優先順を維持して縁の色を横方向と縦方向に分けて探索する。対象外の形式・寸法と旧DLLは従来経路を維持。Godotで全バイト照合し、処理時間、戦闘の決定性、既存試験を確認。技の仕様・演出やステージ素材は変更しない。

```scope
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/tests/check_shot_edges.gd
allow: prototypes/09_strategy/tests/check_shot_edges.gd.uid
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
