# TASK-3206　移植技の戦闘判定と描画
作者依頼 #3206、#228。担当 Codex、起点 bc0b665f。移植技の命中と派生がない装飾を識別し、描画情報を独立した配列で渡す。C++で処理を集約し、GPUへの送出を改善。性能目標は2000体の実戦で60fps。画質、乱数、戦闘順序、派生技の挙動を保つ。
以下の native/ のC++とWindows DLL変更を許可。Linux用同梱バイナリは変更しない。旧APIも保持。照合値の変更は不可。描画比較・専用試験・独立レビューを行う。
```scope
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/core/classic_visual.h
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/native/godot/battle_native.h
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/native/godot/classic_visual.cpp
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/native/godot/terrain_native.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_visual.gd
allow: prototypes/09_strategy/tests/check_classic_visual.gd
deny: prototypes/09_strategy/data/**
```
