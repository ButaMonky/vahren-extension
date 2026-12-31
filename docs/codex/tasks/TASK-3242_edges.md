# TASK-3242　破壊後に周辺の通行経路だけを再計算する

#228 #3212 #3242、担当Codex、起点8c97558b。作者依頼の2000体乱戦高速化・仕様登録・C++とWindows DLL変更・独立レビュー後の取り込み許可。少数セルで全移動層の全隣接を再計算する処理を局所化する。接続変更時は従来の区域番号を守り、地図・移動条件・ルール・復元・初期化の失効を保護する。橋の上下と門、段差・一方通行、移動費、重複と空、広範囲、変更なしを全再計算と比較する。戦闘結果・経路選択・ステージ・セーブ形式は変えない。既存の決定性試験、実機での負荷比較、独立レビューを実施。ローカル固有の部分更新は別途差分検証。

```scope
allow: prototypes/09_strategy/native/core/battle_core.cpp
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_terrain.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_edge_updates.gd
allow: prototypes/09_strategy/tests/check_edge_updates.cpp
deny: prototypes/09_strategy/data/**
```
