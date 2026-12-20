# ISSUE-2263 射程端で出る指定の子弾を親弾の下端に揃える

- 起点 `1334d60f180873e7d40ee0c37c972a0fedce43fc`、枝 `dot/2263-terminal-child-foot`。#2263 の部分修正。対象は原作移植の非回転・等速直進の親が射程端で発する、明示指定した静止子弾の `center=off` の位置のみ。
- 既存の当たり判定と描画が参照する一つの発生座標を補正する。直接発射、途中の周期、接触、寿命終了、空振り消失、回転、スライド・ジョイントのオフセット、未指定、旧セーブは範囲外。互換の指定は真偽値trueのみ。既存配備データ・原作素材は含めない。
- 受入：Windows Godot 素材なしで旧15/19→候補19/19。原作の実配備相当の子の相対描画位置 −48/+8 と、別々の敵へのHP差を再現。対象外15対照の同一性、既存長軸弾回帰。正式Windows DLLで再走し、Windows/Linuxの最終CIを確認。

```scope
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/tests/check_issue_2263_terminal_child_foot.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/tasks/ISSUE-2263-terminal-child-foot.md
allow: docs/codex/reports/2026-12-20_ISSUE-2263-terminal-child-foot.md
```
