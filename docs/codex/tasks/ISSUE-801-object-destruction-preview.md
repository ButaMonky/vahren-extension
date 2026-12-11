# ISSUE-801 物の破壊条件の下見と試験戦闘を照合

- 担当 Codex、起点 `16c54016c2441db97dc2df66c1f4269d3132ee8c`、枝 `codex/801-object-destruction-preview-acceptance`。先行 #1417・#1418、関連 #1160。
- 同じ地図で、個別下見は対象台本のトラックを再生、全体下見は条件付き台本が待機し時刻台本を再生することを確認する。
- 全体下見中に通常の「試験戦闘」を選ぶ。下見の変更を含まない地図と開始条件が試験戦闘のシーンに届き、別の物の破壊では待機し、対象の破壊後は待ち時間を経て一度発動することを確認する。
- 試戦と下見の変化が元の地図に混ざらないことを、作業保存・再読込で確認する。製品コード、UIの設計、既存試験は変更対象外。専用の無音プロフィールで実施する。

```scope
allow: prototypes/09_strategy/tests/check_issue_801_object_destruction_preview.gd
allow: prototypes/09_strategy/tests/check_issue_801_object_destruction_preview.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-801-object-destruction-preview.md
```
