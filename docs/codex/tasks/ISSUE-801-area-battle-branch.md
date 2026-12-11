# ISSUE-801 区域条件から戦果と章の分岐までの受入

- 担当 Codex、起点 `510d8777f97fcccc7855e0d4c398443ee667eb89`、枝 `codex/801-area-battle-branch-acceptance`。関連 #1160。
- マップギミックの条件例を入力せずに挿入し、合図の名前を設定する。作業地図を開き直してゲーム用に書き出す。
- 章から通常戦闘に出撃。戦闘画面への入力で部隊を選んで移動させ、区域に3人と4人が入るケースを比べる。戦果を経由して対応する章の結末を確認する。
- 製品コード、完成済みの試験、UIの見た目や操作仕様は対象外。独立レビュー、範囲検査、PRの試験結果を記録する。

```scope
allow: prototypes/09_strategy/tests/check_issue_801_area_battle_branch.gd
allow: prototypes/09_strategy/tests/check_issue_801_area_battle_branch.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-801-area-battle-branch.md
```

