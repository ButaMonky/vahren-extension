# ISSUE-2267 原作の星弾の透明度変化を合わせる

vt_alpha_absolute_age と原作式の条件が明示され、遅延なし、正の反転間隔、通常直進弾の場合だけ。絶対活動齢で透明度を更新する。既存の幅、高さ、速度、軌跡、寿命、衝突、子弾、HP、既存無印、ほかの弾、配布・現用データ、旧セーブは変更しない。素材なしの回帰と公式Windows DLLで確認する。

```scope
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/native/core_tests/classic_original_alpha_phase_test.cpp
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/tasks/ISSUE-2267-original-star-alpha-cadence.md
allow: docs/codex/reports/2026-12-20_ISSUE-2267-original-star-alpha-cadence.md
```
