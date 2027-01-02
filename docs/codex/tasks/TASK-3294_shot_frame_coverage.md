# TASK-3294　連番画像の透明判定に伴うGPUの読み戻しを抑える

#3294 #228 #3212。描画高速化Codex。起点717d65d4、codex/shot-frame-coverage。作者の2000体乱戦の停止改善、仕様書、C++・Windows DLLの変更と独立レビュー後の取り込み許可による。

RGBA8の技画像の読み込み時にアルファが正かを1画素1ビットで保持する。GPU上で絵を切り出す時に、透明判定に使う区画を元画像のビットから生成する。区画と線形補間の隣接画素はコマの内側に限定。旧DLL、対象外の形式・寸法は従来の処理を維持。描画結果、色、時間、攻撃判定、ステージを変更しない。境界と従来の透明判定との照合、戦闘の決定性、実機の結果・限界を報告する。

```scope
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/native/godot/shot_gpu.h
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_shot_frame_coverage.gd
deny: prototypes/09_strategy/data/**
```
