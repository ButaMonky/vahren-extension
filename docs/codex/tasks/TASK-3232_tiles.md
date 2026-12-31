# TASK-3232　GPUで切り出す技の画像にも透明な区画を省く処理を適用

#228 #3212 #3232、担当Codex。起点6a53d4ab。作者の依頼・許可を受けた移植技の高速化、C++とWindows DLL、仕様登録、独立レビュー後の本線取り込み。#3230 に先行する。大面積の描画対象になった専用の転送済みコマのみ、そのコマの画像を使い透明な区画の印を一度作る。画像そのものはCPU側に保持しない。通常・加色・回転・反転の比較と決定性、既存経路を検査。素材、戦闘、保存形式は変更しない。

```scope
allow: prototypes/09_strategy/native/godot/shot_gpu.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_copied_shot_tiles.gd
deny: prototypes/09_strategy/data/**
```
