# ISSUE-2316 原作互換の停止弾の負周期を保持する

- 起点 `272bdd90967d366fad5fcfa5a645b926804efc7a`（#2228の正式DLLを含む検証枝。親PRが本線に入ってから取り込み）、枝 `dot/2316-stationary-negative-period`。親 #1491・関連 #2237。担当1番。作者の80票の修正指示に基づく、既存機能の限定修正。
- 既存の原作互換設定 `vt_chain` の通常直進型で、初期速度0・有限の寿命をもつ停止弾に限り `next_interval` の負値を保持。原作と同じく符号付きの周期で子弾を発生させる。動き出した弾には適用しない。正周期、0の接触時発火、原作互換OFF、投擲、発射順、寿命は維持。旧セーブ互換・保存の変更なし。
- 受入：Windows Godotの技登録から発射し、寿命3の弾で−1は4発、−2は2発。正1/2も4/2、0と互換OFFの負値は0発（接触なし）。接触ありでは負周期で接触時に余分な子弾を出さない。起点に存在する失敗と今回の差を分離、旧EXの照合値は維持。

```scope
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_issue_2316_negative_period.gd
allow: prototypes/09_strategy/tests/check_issue_2316_negative_period.gd.uid
allow: docs/codex/tasks/ISSUE-2316-negative-period.md
allow: docs/codex/reports/2026-12-20_ISSUE-2316-negative-period.md
```
