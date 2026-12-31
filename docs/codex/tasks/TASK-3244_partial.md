# TASK-3244　動く物の描画行だけを再登録する

#228 #3212 #3244。担当Codex、起点d2d0d4eb。作者依頼の2000体乱戦の高速化、仕様登録・C++・Windows DLLと独立レビュー後の取り込み許可。連番や破壊の進行などで同じ位置に差し替えられる描画行だけを更新し、対象や順番が保証できない場合は全登録を維持する。子の飾り・看板・光源・揺れ・橋下・遮蔽・カメラ移動・戦闘結果を守り、ステージや素材を変更しない。従来処理との比較、実機試験、決定性、独立レビューとCIを行う。ローカル独自の描画行キャッシュは別途検証する。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/native/godot/sprite_batch.cpp
allow: prototypes/09_strategy/native/godot/sprite_batch.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_partial_statics.gd
deny: prototypes/09_strategy/data/**
```
