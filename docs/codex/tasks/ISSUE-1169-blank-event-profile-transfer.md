# ISSUE-1169 登録作品と戦闘中のF5を別プロフィールへ持ち運ぶ

- 担当 Codex。起点 `2c38cc1e`、枝 `codex/1169-blank-event-profile-transfer`。親 #1160・#1169、関連 #681・#1124。先行 #1438。
- 白紙から制作し下見した登録作品を送り手の隔離プロフィールで起動。選択F5から別起動で出撃し、同梱戦場の90刻み目で保存する。
- 受け手は別の新しい隔離プロフィール。作品フォルダーとF5だけを移し、送り手の登録・設定は引き継がない。元の作品フォルダーを読めない状態にし、受け手のゲーム選択から同じ game.json を通常登録する。
- 保存ファイルを改変せず通常タイトルの続きから再開し、移設先の戦場とチェックポイント、戦果、勝利結末を照合する。実施は同一PC、別プロフィール・別フォルダー・別プロセス。
- 成果物は専用試験と報告書。製品・既存試験は変更しない。問題を再現した場合は別Issueに条件を記録する。

```scope
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_profile_transfer.gd
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_profile_transfer.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1169-blank-event-profile-transfer.md
```
