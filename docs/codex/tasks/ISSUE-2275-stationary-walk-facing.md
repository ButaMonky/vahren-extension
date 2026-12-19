# ISSUE-2275 原作式で移動停止中は歩行指示だけで反転しない

- 原作式を使い、技の移動補正が発動中で倍率0以下のとき、歩行を開始できないのにその指示だけでユニットが向きを変えないようにする。攻撃の向き、歩行が可能な倍率、解除後、原作式なしのEXは維持。
- 実配備2技で停止中の左右反転を確認。位置・HP・効果の残り時間を変えない。真偽値、加速、突撃、旧セーブ・配備データは本件の対象外。
- 受け入れ：停止中は歩行方向を保ち、解除後は進む方向へ向く。既存の移動・戦闘回帰と正式Windowsビルドを確認する。

```scope
allow: prototypes/09_strategy/native/core/battle_movement.cpp
allow: prototypes/09_strategy/native/core_tests/issue_2275_walk_lock_facing_test.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/tasks/ISSUE-2275-stationary-walk-facing.md
allow: docs/codex/reports/2026-12-20_ISSUE-2275-stationary-walk-facing.md
```
