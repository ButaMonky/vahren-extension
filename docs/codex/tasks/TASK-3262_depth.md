# TASK-3262　地形窓移動・破壊時の遮蔽候補の並べ替え

#228 #3262 #3212。担当Codex、起点9be429a4、codex/depth3262。作者のカメラ移動と大量破壊時の停止対策、仕様登録、C++とWindows DLL、独立レビュー後の取り込み許可に基づく。大きな候補列の奥行き比較をまとめて行う。Godot 4.7.2で同じ奥行きの順序を含め従来の並びを維持し、未確認の版、旧DLL、小規模な列では従来経路を使う。地形窓・橋下・子部品・地図・戦闘計算は変更しない。等値を含む順序照合、実機描画、check_determinism、範囲検査、独立レビューとCIを行う。照合値は変えない。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/native/godot/terrain_native.cpp
allow: prototypes/09_strategy/native/godot/terrain_native.h
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_depth_order3262.gd
deny: prototypes/09_strategy/data/**
```
