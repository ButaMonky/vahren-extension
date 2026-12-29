# ISSUE-3148 戦闘中の出火煙

作者がステージCodexに本件の登録と取り込みを指名。#228、#3148。元 prototypes-02-09 ec680931、codex/fire-smoke-spec、登録後 codex/fire-smoke。

- 出火煙を木煙・薄煙・油煙・セル調に分ける。C++の独立生成器で煙の形状・明暗を事前計算する。DLL追加なし。戦闘時の素材共有と粒子削減を測定し、風を変更可能にし、占有面積に応じた煙の大きさを調整・検査する。
- battle_view.gd は _fires 周辺の出火、風、停止処理のみ。破壊での残煙・回復・再燃を検証。#3059。既存の反射と影は変更禁止。戦闘計算、地図、保存形式に変更なし。
- 生成の再現性、Godotの読込、4種の表示、複数同時出火の生成時間と描画、停止、他個体への影響を検査。独立レビュー後に本線とローカルへ適用。

```scope
allow: prototypes/09_strategy/tools/smoke_bake.cpp
allow: prototypes/09_strategy/scripts/smoke_pixels.gd
allow: prototypes/09_strategy/scripts/smoke_pixels.gd.uid
allow: prototypes/09_strategy/scripts/fire_smoke.gd
allow: prototypes/09_strategy/scripts/fire_smoke.gd.uid
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_3148_smoke.gd
allow: prototypes/09_strategy/tests/check_issue_3148_smoke.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
deny: prototypes/09_strategy/shaders/**
```
