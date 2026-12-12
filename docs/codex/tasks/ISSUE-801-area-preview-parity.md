# ISSUE-801 区域条件の下見・試験戦闘と本番を照合する

- 担当 Codex。起点 `bf3fbf5c`、枝 `codex/801-area-preview-parity`。親 #801・#1160、先行 #1416・#1419。
- 区域内の味方が4人に達してから0.5秒後に始まる台本を、既存の関数例の挿入から作る。個別下見は条件を外した演出を、全体下見は条件の待機を示す。
- 全体下見の編成から実際の試験戦闘を起動する。3人と4人を、部隊選択と移動命令によって比較する。同じ作業地図から通常戦闘へ書き出し、合図と戦果の分岐まで既存試験を再利用する。台本や編集元の地図に下見・試験戦闘の状態を混ぜない。
- 既存の製品コード、画面や操作の仕様、既存試験は変更しない。条件の直接選択画面は別途。

```scope
allow: prototypes/09_strategy/tests/check_issue_801_area_preview_parity.gd
allow: prototypes/09_strategy/tests/check_issue_801_area_preview_parity.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-801-area-preview-parity.md
```
