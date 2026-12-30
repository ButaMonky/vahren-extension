# TASK-3212　移植兵2000体の乱戦の計測と高速化
作者依頼 #3212、#228、担当 Codex、起点a4651e83。ローカル実機で戦闘・技の派生・描画準備を分離計測する。敵味方の候補の絞り込み、技の処理と描画準備の重複を省く。平均30fps以上を目指し、最終目標は60fps。攻撃判定、距離と同距離の選択、派生順、乱数、画質・重なり順、旧DLL互換と照合値を維持。仕様変更時は作者に相談。独立レビューを実施。
次の C++、Windows DLL と描画スクリプト、試験の変更を許可。#3201 の瓦礫判定、素材、ステージ、技定義は対象外。
```scope
allow: prototypes/09_strategy/native/core/battle_move_style.cpp
allow: prototypes/09_strategy/native/core/battle_unit.cpp
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/core/battle_support.cpp
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/native/godot/terrain_native.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_shot_shadows.gd
deny: prototypes/09_strategy/data/**
```
