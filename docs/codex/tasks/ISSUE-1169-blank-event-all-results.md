# ISSUE-1169 同じ白紙制作作品の勝敗・撤退・時間切れの受入

- 担当 Codex。起点 `b911280e`、枝 `codex/1169-blank-event-all-results`。親 #1160、関連 #1115・#1121・#1132。先行 #1435・#1438・#1439。
- 白紙で作る「草地で会う二つの旅団」に、作者画面から撤退と時間切れ専用の結末を足し、従来の勝利・敗北とともに下見する。戦闘制限も作者の既存画面で設定する。
- 一度保存して厳格に読み直し、作品一式を移設・通常登録。同じ登録作品の通常プレイで4決着を発生させ、戦果画面のF5から通常タイトルで再開して該当する結末を確認する。撤退・時間切れは戦場から生存兵を独立に数え、領有、兵数、帰還、資金、経験値、戦果の重複がないことを照合する。
- 試験は既存の作者・通常プレイ経路の自動受入。報告、範囲検査、独立レビュー。製品・既存試験・作品データへの変更は別作業。

```scope
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_all_results.gd
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_all_results.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1169-blank-event-all-results.md
```
