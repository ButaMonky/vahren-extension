# ISSUE-2248 指定されたエフェクトの拡大開始を表示だけ補正する

担当3番。起点 `15d6851f22b3f5b8ae5c9206509526ff8b19c66c`、隔離 `dot/2248-dtswk3-visual-size`。先行 #2588 を保全する。

元定義の同一性と厳密なopt-inを満たす dtswk3_expand_prpr1 のみ。既存の実弾経過を読み取り、対象の描画サイズだけ補正する。対象不可視・画面外・別部品は新規読み取りなし。同じ更新では最大1回。別部品、弾の内部寸法、当たり、HP、寿命、保存・既存配備はそのまま。原作局所の更新、2距離の通常EX、実GPU、フレーム飛び、対象外と性能の回帰を確認。公開テストは自作のみ。Windows DLLは当該ソースの正式Native CI結果に限り別コミット。

```scope
allow: docs/codex/tasks/ISSUE-2248-dtswk3-visual-size.md
allow: prototypes/09_strategy/native/godot/battle_native.h
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/tests/check_issue_2248_visual_dimensions.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
```
