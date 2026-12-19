# ISSUE-2270 原作移植の麻痺・石化を自然解除する

- 対象は原作戦闘モードが有効で、毎秒回復が0、行動回の状態回復が正の設定のみ。麻痺・石化中は移動・技の選択や発射・HP/MP自然回復を止めたまま、行動の周期に従い状態値だけを戻す。固定物と一般スタンには適用しない。
- 毎秒回復との併用、両回復0、一般スタンの順序・結果は変えない。毒のダメージ計算、状態付与率、他の失敗、旧セーブは対象外。実データ・原作素材は含めない。
- 停止している更新の後半でも回復・強化の術者として動かない。解除した当日の戦闘更新の次から通常の支援を再開。一般スタン・毎秒回復併用と、未ロックの支援順序は変えない。
- 受け入れ：合成の実戦エンジンで麻痺・石化、1発の着弾から解除と移動・反撃を確認。反撃は解除後のみ。非対象12条件、固定シード既存照合値は維持。

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_core.cpp
allow: prototypes/09_strategy/native/core/battle_support.cpp
allow: prototypes/09_strategy/native/core_tests/issue_2270_support_phase_guard_test.cpp
allow: prototypes/09_strategy/native/core/battle_damage.cpp
allow: prototypes/09_strategy/native/core/battle_unit.cpp
allow: prototypes/09_strategy/native/core_tests/issue_2270_status_lock_test.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/tasks/ISSUE-2270-status-lock-recovery.md
allow: docs/codex/reports/2026-12-20_ISSUE-2270-status-lock-recovery.md
```

