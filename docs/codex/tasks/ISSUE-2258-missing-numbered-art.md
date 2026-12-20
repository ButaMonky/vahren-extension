# ISSUE-2258 原作で全欠番の連番画像を通常シートと区別

元の配布画像索引から番号付き画像が全欠番と確認した部品のために、明示真偽値の印を用意する。標準の実戦描画・技の下見で部品本体のみを省略する。影・点滅・ラベル・衝突・ダメージ・タイマーは不変。既存の画像シートや不明な部分欠番、術者画像@@、素材の配備・旧セーブを自動変更しない。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/scripts/strategy/classic_skill_playback_view.gd
allow: prototypes/09_strategy/tests/check_issue_2258_missing_art.gd
allow: docs/codex/tasks/ISSUE-2258-missing-numbered-art.md
allow: docs/codex/reports/2026-12-20_ISSUE-2258-missing-numbered-art.md
```
